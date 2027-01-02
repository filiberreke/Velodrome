# Sfeer in de stadions

Tijdens wedstrijden en toernooien hoor je publiek, een speaker en muziek, en meteen na de aankomst een luid nummer. Alles zit in `game/stadium_atmosphere.gd`. Dat script kijkt enkel mee en verandert niets aan een wedstrijd. Het volume staat bij Instellingen, Beeld, "Sfeer in het stadion"; 0 % is stil.

## Publiek
Drie lagen (`murmur`, `cheer`, `roar`) gaan in elkaar over volgens `excitement` (0 tot 1). Het publiek zwelt aan voor een tussensprint, als iemand bijna een ronde pakt, bij een afvalling, in de laatste ronde en bij de aankomst. Voor een staande start wordt het stil. `CALM` is het niveau als er niets bijzonders gebeurt.

## Speaker
- **Taal:** Nederlands in Gent, Frans in Roubaix, Duits in Berlijn. In het Vélodrome volgt hij de taalinstelling van het spel: Nederlands of Engels (`HALLS`).
- **Zinnen:** `game/assets/source_blender/stadium/speaker_lines.py`. Na een wijziging schrijft `python make_speaker.py` de lijst voor het spel, `game/stadium_speaker.gd`.
- **Opnames:** één bestand per taal, in de volgorde van de lijst, met twee seconden stilte tussen de zinnen. `python make_speaker.py nl <opname> <map van sherpa-onnx-whisper-small>` knipt het, herkent de zinnen, neemt bij herhaling de laatste versie en voegt de megafoon en de echo toe. De uitvoer meldt `MISSING` voor een zin die ontbreekt en `CHECK` voor een zin die slecht herkend is.
- **Zonder opname** blijft een zin stil. Zijn er meerdere zinnen voor een moment, dan kiest het spel eerst uit de opgenomen zinnen.
- **Volume:** de speaker praat mee met de zaal (`_voice_db`). Op een rustig moment zit hij boven publiek en muziek, in de finale er net onder.

## Nummer na de aankomst
`FINISH_SONGS`: het eerste bestand dat bestaat, nu "See My Back" vanaf de drop. Zonder bestand speelt het slot van een zaalnummer.

## Bronnen en rechten
- Muziek (`make_music.py`) en speaker zijn eigen werk.
- Publiek (`make_crowd.py`): deels synthetisch, deels geroepen woorden met de Piper-stem `en_GB-vctk-medium`, gebaseerd op het CSTR VCTK Corpus (CC BY 4.0, University of Edinburgh). Die naamsvermelding hoort bij de credits van het spel.

## Test
`game/tests/test_stadium_atmosphere.gd` rijdt een puntenkoers, afvalling, tijdrit, keirin en toernooirit. Met `-- listen` rijdt hij een puntenkoers in echte tijd en bewaart hij het geluid als `user://stadium.wav`.
