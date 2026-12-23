const labels = {
  nl: {
    discipline:'Discipline', rank:'Klassering', participants:'Deelnemers', points:'Wedstrijdpunten',
    lap:'Rondelengte', omnium:'Omniumstand', stages:'onderdelen',
    scratch:'Scratch', pointsRace:'Puntenkoers', elimination:'Afvalling', keirin:'Keirin',
    individualPursuit:'Individuele achtervolging', teamPursuit:'Ploegachtervolging', madison:'Madison',
    timeTrial:'Tijdrit', tempo:'Temporace', flyingLap:'Vliegende ronde', flying200:'Vliegende 200 m', h2hSprint:'Sprint',
  },
  en: {
    discipline:'Discipline', rank:'Placing', participants:'Participants', points:'Race points',
    lap:'Lap length', omnium:'Omnium standing', stages:'events',
    scratch:'Scratch', pointsRace:'Points race', elimination:'Elimination', keirin:'Keirin',
    individualPursuit:'Individual pursuit', teamPursuit:'Team pursuit', madison:'Madison',
    timeTrial:'Time trial', tempo:'Tempo race', flyingLap:'Flying lap', flying200:'Flying 200 m', h2hSprint:'Sprint',
  },
};

export function detailMetrics(details, language) {
  const t = labels[language];
  const format = new Intl.NumberFormat(language, {maximumFractionDigits:3});
  const rows = [];
  if (details.track) rows.push([t.lap, format.format(details.track.lapLengthMm / 1000) + ' m']);
  if (details.race) {
    const {discipline, rank, participants, points, omnium} = details.race;
    rows.push([t.discipline, t[discipline === 'points' ? 'pointsRace' : discipline]]);
    if (rank !== undefined) rows.push([t.rank, format.format(rank)]);
    if (participants !== undefined) rows.push([t.participants, format.format(participants)]);
    if (points !== undefined) rows.push([t.points, format.format(points)]);
    if (omnium) {
      const unit = language === 'nl' ? 'punten' : 'points';
      rows.push([t.omnium, `${omnium.rank}/${omnium.participants} · ${format.format(omnium.points)} ${unit} · ${omnium.completedEvents}/4 ${t.stages}`]);
    }
  }
  return rows;
}
