"""FTMS 0x11 road model with virtual gearing and one serialized writer.

At physical speed v and virtual ratio k, requested power scales road forces
by k and aerodynamic force by k**3. Trainer-internal mass/physics remain unknown;
this is an approximation of virtual gearing, not mechanical gear shifting.
"""
import json
import math
from pathlib import Path
import struct
import time

SIMULATION_FEATURE = 1 << 13
PUSH_GRADE_MAX = 1.5
PUSH_GRADE_RATE = 5.0
PUSH_DURATION_MAX_MS = 5000
CASSETTES = ('track', 'road')
ROAD_GEARS_MAX = 24
CONFIG_PATH = Path(__file__).with_name('simulation_config.json')

def finite_number(value, minimum, maximum):
    return type(value) in (int, float) and minimum <= value <= maximum and math.isfinite(value)

def validate_aero_scale(value):
    if not finite_number(value, 0, 1):
        raise ValueError('aero_scale moet een eindig getal van 0..1 zijn')
    return float(value)

def grade_units(value):
    if not finite_number(value, -20, 20):
        raise ValueError('grade_pct moet een eindig getal van -20.00 t/m 20.00 zijn')
    scaled = value * 100
    if abs(scaled - round(scaled)) > 0.000001:
        raise ValueError('grade_pct heeft maximaal twee decimalen')
    return round(scaled)

def validate_grade_rate(value):
    if not finite_number(value, 0.1, 100):
        raise ValueError('ramp_pct_per_s moet 0.1..100 zijn')
    return float(value)

def encode_simulation(grade_pct, crr, cw):
    # These values are already modelled, not the incoming game grade.
    if not (finite_number(grade_pct, -327.68, 327.67)
            and finite_number(crr, 0, 0.0255) and finite_number(cw, 0, 2.55)):
        raise ValueError('Simulatieparameters passen niet in FTMS; geen stille begrenzing')
    return b'\x11' + struct.pack('<hhBB', 0, round(grade_pct * 100), round(crr * 10000), round(cw * 100))

def model(grade_pct, factor, crr, cw):
    theta = math.atan(grade_pct / 100)
    sin_effective = factor * math.sin(theta)
    if abs(sin_effective) >= 1:
        raise ValueError('Effectieve helling niet representeerbaar')
    effective_theta = math.asin(sin_effective)
    return (math.tan(effective_theta) * 100,
            crr * factor * math.cos(theta) / math.cos(effective_theta), cw * factor**3)

def add_push_grade(base_grade, push_grade):
    # FTMS uses grade angle. Add the desired gravity force after virtual gearing,
    # so a gear change only changes the regular road forces.
    slope = math.sin(math.atan(base_grade / 100)) + push_grade / 100
    return math.tan(math.asin(slope)) * 100


class RoadSimulation:
    def __init__(self, clock=time.monotonic, config_path=CONFIG_PATH):
        config = json.loads(Path(config_path).read_text(encoding='utf-8'))
        self.cassettes = {}
        # 2 is the highest factor that fits FTMS: the wind coefficient grows with its cube.
        for cassette, key, lowest, most in (('track', 'gear_factors', 0.5, 12), ('road', 'road_gear_factors', 0.2, ROAD_GEARS_MAX)):
            factors = config.get(key)
            if not isinstance(factors, list) or not 12 <= len(factors) <= most or any(not finite_number(x, lowest, 2) for x in factors):
                raise ValueError(f'simulation_config: {key} vereist 12 tot {most} waarden van {lowest}..2')
            if any(b <= a for a, b in zip(factors, factors[1:])):
                raise ValueError(f'simulation_config: {key} moeten strikt oplopen')
            self.cassettes[cassette] = factors
        self.cassette = 'track'
        self.crr = config.get('rolling_resistance')
        self.cw = config.get('wind_resistance')
        self.rate = validate_grade_rate(config.get('grade_ramp_pct_per_s'))
        self.factor_rate = config.get('gear_factor_per_s')
        if not (finite_number(self.crr, 0, .0255) and finite_number(self.cw, 0, 2.55)
                and finite_number(self.factor_rate, 0.01, 5)):
            raise ValueError('simulation_config: ongeldige weerstandscoefficienten/versnellingsramp')
        # Verify the entire permitted domain, not just the current gear/grade.
        for factor in [*self.cassettes['track'], *self.cassettes['road'], 1.0]:
            for grade in (-20, 0, 20):
                encode_simulation(*model(grade, factor, self.crr, self.cw))
        self.clock = clock
        self.reset()

    @property
    def factors(self):
        return self.cassettes[self.cassette]

    def change_cassette(self, cassette, gear):
        # Track gears stay close together; climbs need a far lower first gear, descents a higher last one.
        # Returns the gear that feels most like the current one.
        if cassette == self.cassette:
            return gear
        current = self.factors[gear - 1]
        self.cassette = cassette
        return 1 + min(range(len(self.factors)), key=lambda i: abs(math.log(self.factors[i] / current)))

    def reset(self):
        self.grade = 0.0
        self.push_grade = 0.0
        self.factor = 1.0
        self.aero_scale = 1.0
        self.last_time = self.clock()
        self.last_packet = None

    def target(self, grade, gear):
        return model(grade, self.factors[gear - 1], self.crr, self.cw)

    def confirmed(self):
        if self.last_packet is None:
            return None
        wind, grade, crr, cw = struct.unpack('<hhBB', self.last_packet[1:])
        return {'grade_pct': grade / 100, 'wind_mps': wind / 1000,
                'crr': crr / 10000, 'cw': cw / 100}

    async def tick(self, controller, target_grade, gear, aero_scale=1.0, push_grade=0.0):
        aero_scale = validate_aero_scale(aero_scale)
        now = self.clock()
        dt = min(0.35, max(0.0, now - self.last_time))
        self.last_time = now
        target_factor = self.factors[gear - 1]
        def approach(current, target, step):
            return current + max(-step, min(step, target - current))
        grade = approach(self.grade, target_grade, self.rate * dt)
        factor = approach(self.factor, target_factor, self.factor_rate * dt)
        # Scale only air resistance; gravity, rolling resistance and gearing stay intact.
        # Slew in either direction to avoid a step when entering/leaving a wheel.
        aero = approach(self.aero_scale, aero_scale, 2.0 * dt)
        # Slew the onset and live updates. At expiry the bounded surcharge is
        # removed on this write without extending the temporary load.
        extra = approach(self.push_grade, push_grade, PUSH_GRADE_RATE * dt) if push_grade else 0.0
        base_grade, crr, cw = model(grade, factor, self.crr, self.cw * aero)
        packet = encode_simulation(add_push_grade(base_grade, extra) if extra else base_grade, crr, cw)
        if packet != self.last_packet:
            await controller.command(packet)
            self.last_packet = packet
        self.grade, self.factor, self.aero_scale = grade, factor, aero
        self.push_grade = extra
        return (abs(grade - target_grade) < 1e-8 and abs(factor - target_factor) < 1e-8
                and abs(aero - aero_scale) < 1e-8 and abs(extra - push_grade) < 1e-8)

