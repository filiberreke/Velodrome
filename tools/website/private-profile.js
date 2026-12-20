import { fetchPrivateSettings, groups } from './private-profile-data.js';

const labels = {
  nl: {
    loading:'Privéinstellingen ophalen…', permission:'Geef de website leestoegang tot je privéinstellingen.',
    missing:'Je gegevens verschijnen automatisch zodra de game ze heeft gesynchroniseerd.',
    failure:'Privégegevens konden niet worden geladen. Probeer opnieuw.',
    conflict:'Er staan verschillende versies in je privéruimte. Kies de gewenste versie in de game.',
    powerEmpty:'Er staan nog geen vermogensrecords in je privéruimte.',
    powerConflict:'Synchroniseer in de game om de nieuwste vermogensrecords samen te voegen.',
    groups:['Renner', 'Fysiologie', 'Uiterlijk', 'Weergave', 'Wedstrijden', 'Achtervolging', 'Madison', 'Taal'],
    fields:['Naam', 'Gewicht', 'FTP', 'Maximale hartslag', 'FTP-bron', 'FTP bijgewerkt', 'Outfit', 'Helm', 'Vizier',
      'Toon wedstrijdintro', 'Baan', 'AI-niveau', 'Dernytempo', 'Individuele afstand', 'Ploegafstand', 'Ploeggrootte',
      'Geavanceerde modus', 'Geslaagde aflossingen', 'Taal'],
    yes:'Ja', no:'Nee', configured:'Lokaal geconfigureerd', default:'Standaard', white:'Wit', donker:'Donker',
    doorzichtig:'Doorzichtig', manual:'Handmatig', ramp_test:'Ramptest', twenty_minute_test:'20-minutentest',
    opponent:'Tegenstander', ai:'AI-renner', replay:'Replay', aiStrength:'AI-sterkte', replayStrength:'Replaysterkte',
    sides:['Individueel', 'Ploeg van drie', 'Ploeg van vier'],
    duration:'Duur', best:'Beste gemiddelde vermogen', recorded:'Datum',
    omniumEmpty:'Er zijn nog geen gesynchroniseerde omniumwedstrijden.',
    omniumTitle:'Omnium', active:'Bezig', completed:'Voltooid', stopped:'Gestopt', expired:'Verlopen',
    events:'onderdelen afgerond', place:'Plaats', points:'punten', lastSaved:'Laatst opgeslagen',
  },
  en: {
    loading:'Loading private settings…', permission:'Grant the website read access to your private settings.',
    missing:'Your data will appear automatically once the game has synced it.',
    failure:'Private data could not be loaded. Try again.',
    conflict:'Your Personal Space contains conflicting versions. Choose the version you want in the game.',
    powerEmpty:'There are no power records in your Personal Space yet.',
    powerConflict:'Sync in the game to combine your latest power records.',
    groups:['Rider', 'Physiology', 'Appearance', 'Presentation', 'Races', 'Pursuit', 'Madison', 'Language'],
    fields:['Name', 'Weight', 'FTP', 'Maximum heart rate', 'FTP source', 'FTP updated', 'Outfit', 'Helmet', 'Visor',
      'Show race intro', 'Track', 'AI difficulty', 'Derny pace', 'Individual distance', 'Team distance', 'Team size',
      'Advanced mode', 'Successful exchanges', 'Language'],
    yes:'Yes', no:'No', configured:'Configured locally', default:'Default', white:'White', donker:'Dark',
    doorzichtig:'Clear', manual:'Manual', ramp_test:'Ramp test', twenty_minute_test:'20-minute test',
    opponent:'Opponent', ai:'AI rider', replay:'Replay', aiStrength:'AI strength', replayStrength:'Replay strength',
    sides:['Individual', 'Three-rider team', 'Four-rider team'],
    duration:'Duration', best:'Best average power', recorded:'Date',
    omniumEmpty:'There are no synced omnium tournaments yet.',
    omniumTitle:'Omnium', active:'In progress', completed:'Completed', stopped:'Stopped', expired:'Expired',
    events:'events completed', place:'Place', points:'points', lastSaved:'Last saved',
  },
};

function canonical(value) {
  if (Array.isArray(value)) return value.map(canonical);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, canonical(value[key])]));
  }
  return value;
}

export function mountPrivateProfile(root, language, authorize) {
  const t = labels[language];
  const document = root.ownerDocument;
  const get = (name) => root.querySelector(`[data-${name}]`);
  const configStatus = get('settings-status');
  const powerStatus = get('power-status');
  const config = get('settings-content');
  const power = get('power-content');
  const omniumStatus = get('omnium-status');
  const omniums = get('omnium-content');
  const access = get('settings-access');
  const reload = get('settings-refresh');
  let session;
  let controller;
  const number = new Intl.NumberFormat(language, {maximumFractionDigits:2});
  const watts = new Intl.NumberFormat(language, {maximumFractionDigits:3});
  const dates = new Intl.DateTimeFormat(language, {dateStyle:'medium'});
  const percent = new Intl.NumberFormat(language, {style:'percent', maximumFractionDigits:1});
  const fmt = (n, denominator, unit) => Number.isSafeInteger(n) && n > 0 ? number.format(n / denominator) + ' ' + unit : '';
  const say = (value) => typeof value === 'boolean' ? t[value ? 'yes' : 'no'] : '';
  const text = (value) => typeof value === 'string' ? value : '';
  const option = (value) => typeof value === 'string' ? (Object.hasOwn(t, value) && typeof t[value] === 'string' ? t[value] : value.replaceAll('_', ' ')) : '';
  const percentage = (n) => Number.isSafeInteger(n) ? percent.format(n / 1000) : '';
  const date = (value) => {
    if (typeof value !== 'number' && typeof value !== 'string') return '';
    const parsed = new Date(value);
    return Number.isFinite(parsed.valueOf()) ? dates.format(parsed) : '';
  };
  const elt = (tag, value) => {
    const node = document.createElement(tag);
    if (value) node.textContent = value;
    return node;
  };

  function showSettings(data) {
    for (const [index, group] of groups.entries()) {
      const heads = data.get(group);
      if (!heads?.length) continue;
      const section = elt('section');
      section.append(elt('h3', t.groups[index]));
      config.append(section);
      const current = JSON.stringify(canonical(heads[0]));
      if (heads.some((value) => JSON.stringify(canonical(value)) !== current)) {
        section.append(elt('p', t.conflict));
        continue;
      }
      const v = heads[0];
      const list = elt('dl');
      list.className = 'settings-values';
      const row = (label, value, kit) => {
        if (value === '') return;
        const name = elt('dt', typeof label === 'number' ? t.fields[label] : label);
        const description = elt('dd', value);
        if (kit && typeof kit[1] === 'string') {
          const preview = elt('span');
          preview.className = 'kit-swatch';
          preview.dataset[kit[0]] = kit[1];
          preview.setAttribute('aria-hidden', 'true');
          description.prepend(preview);
        }
        list.append(name, description);
      };
      switch (group) {
        case 'riderProfile': row(0, text(v.displayName)); break;
        case 'riderPhysiology':
          row(1, fmt(v.weightGrams, 1000, 'kg')); row(2, fmt(v.ftpMilliwatts, 1000, 'W'));
          row(3, fmt(v.maxHeartRateBpm, 1, 'bpm')); row(4, option(v.ftpSource)); row(5, date(v.ftpUpdatedAt));
          break;
        case 'riderAppearance':
          row(6, option(v.outfitId), ['outfit', v.outfitId]); row(7, option(v.helmetId), ['helmet', v.helmetId]); row(8, option(v.visorId));
          break;
        case 'presentation': row(9, say(v.alwaysShowIntro)); break;
        case 'racePreferences':
          row(10, new Map([['gent','Gent'], ['roubaix','Roubaix'], ['velodrome','Vélodrome']]).get(v.venueId) ?? text(v.venueId));
          row(11, percentage(v.aiDifficultyPermille)); row(12, percentage(v.keirinDernyPermille));
          break;
        case 'pursuitPreferences':
          row(13, fmt(v.individualDistanceMm, 1000, 'm')); row(14, fmt(v.teamDistanceMm, 1000, 'm'));
          row(15, fmt(v.teamSize, 1, '').trim());
          for (const [i, side] of [v.individual, v.teamThree, v.teamFour].entries()) {
            if (!side) continue;
            const opponent = [option(side.opponent), side.opponent === 'ai' && text(side.aiRiderId)].filter(Boolean).join(' · ');
            row(`${t.sides[i]} · ${t.opponent}`, opponent);
            row(`${t.sides[i]} · ${t.aiStrength}`, percentage(side.aiStrengthPermille));
            row(`${t.sides[i]} · ${t.replayStrength}`, percentage(side.replayStrengthPermille));
          }
          break;
        case 'madisonProgress':
          row(16, say(v.progress?.advancedUnlocked));
          if (Number.isSafeInteger(v.progress?.lastSuccesses) && Number.isSafeInteger(v.progress.lastAttempts)) {
            row(17, `${v.progress.lastSuccesses}/${v.progress.lastAttempts}`);
          }
          break;
        case 'language': row(18, ({nl:'Nederlands', en:'English'})[v.locale] ?? ''); break;
      }
      section.append(list);
    }
  }

  async function load(active, quiet = false) {
    if (!quiet || session !== active) clear();
    else controller?.abort();
    session = active;
    const source = controller = new AbortController();
    root.hidden = false;
    reload.disabled = true;
    if (!quiet) configStatus.textContent = t.loading;
    try {
      const data = await fetchPrivateSettings(active, AbortSignal.any([source.signal, AbortSignal.timeout(20000)]));
      if (source.signal.aborted) return;
      config.replaceChildren();
      power.replaceChildren();
      omniums.replaceChildren();
      powerStatus.textContent = '';
      access.hidden = true;
      configStatus.textContent = data.size ? '' : t.missing;
      showSettings(data);
      showPower(data.get('riderPowerRecords') ?? []);
      showOmniums(data);
    } catch (error) {
      if (source.signal.aborted) return;
      access.hidden = error.message !== 'ride_permission';
      configStatus.textContent = access.hidden ? t.failure : t.permission;
    } finally { if (!source.signal.aborted) reload.disabled = false; }
  }

  function clear() {
    controller?.abort();
    session = undefined;
    root.hidden = true;
    access.hidden = true;
    configStatus.textContent = '';
    powerStatus.textContent = '';
    config.replaceChildren();
    power.replaceChildren();
    omniumStatus.textContent = '';
    omniums.replaceChildren();
  }

  reload.addEventListener('click', () => { if (session) void load(session); });
  access.addEventListener('click', () => { if (session) void authorize(session); });
  function showOmniums(data) {
    const groups = [...data].filter(([key]) => key.startsWith('omnium:'));
    omniumStatus.textContent = groups.length ? '' : t.omniumEmpty;
    for (const [, heads] of groups) {
      // Concurrent checkpoints stay visible rather than silently discarding progress.
      for (const value of heads) {
        const section = elt('section');
        section.append(elt('h3', `${t.omniumTitle} · ${t[value.status]}`));
        section.append(elt('p', `${value.stages.length}/4 ${t.events}`));
        const player = value.riders.find(rider => rider?.isPlayer === true);
        const standing = value.overall.find(row => row?.riderId === player?.id);
        if (standing && Number.isSafeInteger(standing.rank) && Number.isSafeInteger(standing.points)) {
          section.append(elt('p', `${t.place} ${standing.rank}/${value.riders.length} · ${standing.points} ${t.points}`));
        }
        const saved = date(value.lastSeenAt);
        if (saved) section.append(elt('p', `${t.lastSaved}: ${saved}`));
        if (heads.length > 1) section.append(elt('p', t.conflict));
        omniums.append(section);
      }
    }
  }
  function showPower(heads) {
    if (!heads.length) {
      powerStatus.textContent = t.powerEmpty;
      return;
    }
    const current = JSON.stringify(canonical(heads[0]));
    if (heads.some((value) => JSON.stringify(canonical(value)) !== current)) {
      powerStatus.textContent = t.powerConflict;
      return;
    }
    const efforts = Array.isArray(heads[0].efforts) ? heads[0].efforts : [];
    const rows = efforts.filter((effort) => Number.isSafeInteger(effort?.durationSeconds) && effort.durationSeconds > 0
      && Number.isSafeInteger(effort.averagePowerMilliwatts) && effort.averagePowerMilliwatts >= 0);
    if (!rows.length) {
      powerStatus.textContent = t.powerEmpty;
      return;
    }
    const table = elt('table');
    const heading = table.createTHead().insertRow();
    for (const label of [t.duration, t.best, t.recorded]) {
      const cell = elt('th', label);
      cell.scope = 'col';
      heading.append(cell);
    }
    const body = table.createTBody();
    for (const effort of rows) {
      const seconds = effort.durationSeconds;
      const row = body.insertRow();
      const duration = elt('th', seconds % 60 === 0 ? `${seconds / 60} min` : `${seconds} s`);
      duration.scope = 'row';
      row.append(duration);
      row.insertCell().textContent = watts.format(effort.averagePowerMilliwatts / 1000) + ' W';
      const local = /^\d{4}-\d{2}-\d{2}$/.test(effort.localDate) && date(effort.localDate + 'T12:00:00Z');
      row.insertCell().textContent = local || (effort.recordedAtMs > 0 ? date(effort.recordedAtMs) : '') || '—';
    }
    power.append(table);
  }
  return { load, clear };
}
