"""Road gears for the climbs outside the stadium; track gears stay unchanged."""
import unittest
from unittest.mock import patch

import test_bridge as base
from combined_mode import CommandError
from udp_commands import decode_command


class RoadCassette(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.clock = base.Clock()
        self.c = base.ready(self.clock)
        self.c.simulation_supported = True

    def grade(self, value, **extra):
        return self.c.accept('set_grade', {'grade_pct': value, 'ramp_pct_per_s': 100, **extra})

    def test_default_is_track(self):
        self.assertTrue(self.c.status()['road_cassette_supported'])
        self.grade(5)
        self.assertEqual(self.c.status()['cassette'], 'track')
        self.assertEqual(self.c.shifter.gear, 4)

    def test_change_keeps_the_feel_and_returns(self):
        self.grade(2, cassette='road')
        self.assertEqual((self.c.shifter.gear, self.c.status()['gear_factor']), (17, 1))
        self.grade(3, cassette='road')
        self.assertEqual(self.c.shifter.gear, 17)
        self.grade(0)
        self.assertEqual((self.c.shifter.gear, self.c.status()['gear_factor']), (4, 1))

    def test_lowest_gear_makes_stockeu_rideable(self):
        self.grade(18, cassette='road')
        for i in range(25):
            with patch('virtual_shift.time.monotonic', return_value=100 + i):
                self.c.on_button('SHIFT_DOWN_LEFT')
        self.assertEqual(self.c.shifter.gear, 1)
        self.assertLess(self.c.status()['effective_grade_pct'], 5)

    def test_signal_loss_keeps_the_climbing_gear(self):
        self.grade(10, cassette='road')
        self.c.shifter.select_gear(2)
        self.c.suspend('trainer_data_timeout')
        self.c.waiting_for_feedback = False
        self.c.accept('set_mode', {'mode': 'SIM'})
        self.grade(10, cassette='road')
        self.assertEqual(self.c.shifter.gear, 2)

    def test_24_gears_up_to_the_ftms_limit(self):
        self.grade(-8, cassette='road')
        self.assertEqual(self.c.status()['gears'], 24)
        for i in range(25):
            with patch('virtual_shift.time.monotonic', return_value=100 + i):
                self.c.on_button('SHIFT_UP_RIGHT')
        self.assertEqual((self.c.shifter.gear, self.c.status()['gear_factor'], self.c.selected_gear()), (24, 2, 24))
        steps = [b / a for a, b in zip(self.c.road.factors, self.c.road.factors[1:])]
        self.assertTrue(all(1.09 < step < 1.12 for step in steps), steps)

    def test_track_keeps_twelve(self):
        self.grade(0, cassette='road')
        self.c.shifter.select_gear(24)
        self.grade(0)
        self.assertEqual((self.c.shifter.gear, self.c.status()['gears']), (12, 12))
        with patch('virtual_shift.time.monotonic', return_value=100):
            self.c.on_button('SHIFT_UP_RIGHT')
        self.assertEqual(self.c.shifter.gear, 12)

    async def test_resistance_levels_survive_24_gears(self):
        # The console or a trainer without simulation falls back to twelve levels.
        self.grade(0, cassette='road')
        levels = []
        for gear in range(1, 25):
            self.c.shifter.select_gear(gear)
            levels.append(self.c.shifter.target)
        self.assertEqual((levels[0], levels[-1]), (1.5, 5.0))
        self.assertEqual(levels, sorted(levels))
        self.c.accept('set_mode', {'mode': 'SIM'})
        self.assertEqual(self.c.selected_gear(), None if self.c.mode != 'SIM' else 24)

    def test_invalid_is_atomic(self):
        for value in ('gravel', None, 1, [], {}):
            with self.assertRaises(CommandError):
                self.grade(7, cassette=value)
            self.assertEqual((self.c.grade_pct, self.c.shifter.gear), (0, 4))

    def test_schema(self):
        _, _, params = decode_command(base.packet('set_grade', grade_pct=1, cassette='road'))
        self.assertEqual(params['cassette'], 'road')

    async def test_change_is_ramped_on_the_trainer(self):
        controller = base.FakeController()
        sender = base.SimpleNamespace(connected=True, last_received=100, last_power=100)
        self.grade(10, cassette='road')
        self.c.shifter.select_gear(1)
        previous = self.c.road.factor
        for _ in range(30):
            self.clock.advance(.1)
            sender.last_received = sender.last_power = self.clock()
            await self.c.tick(controller, sender)
            self.assertLessEqual(abs(self.c.road.factor - previous), .0501)
            previous = self.c.road.factor
        self.assertAlmostEqual(self.c.road.factor, .2)
        self.assertAlmostEqual(self.c.status()['confirmed_simulation']['grade_pct'], 2.0, delta=.05)
