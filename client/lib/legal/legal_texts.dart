/// Bundled German legal texts (DRAFT — team draft, DPO/legal review before any
/// external pilot use, per the Phase 3 approval). Changing a text bumps the
/// version string so re-acceptance is recorded.
library;

const String legalVersion = 'terms_v0.1-draft';

const String impressumText = '''
Impressum (Entwurf)

Unison Voice — „KI übersetzt einzigartige Stimmen"
DHBW INDIS-Studienprojekt, Team Unison Voice (Zhale Daud, Mira Holzer, Jonathan, Ayush Diyundi)
Duale Hochschule Baden-Württemberg, Friedrichstraße 14, 70174 Stuttgart

Kontakt: über das Projektteam (Kontaktdaten werden vor der ersten Pilotnutzung ergänzt).
Hinweis: Dieser Prototyp ist ein Forschungsprojekt. Er ist kein Medizinprodukt im Sinne einer CE-Kennzeichnung und ersetzt keine Therapie.
''';

const String privacyText = '''
Datenschutzerklärung (Entwurf — Kurzfassung in leichter Sprache)

1. Was die App macht: Sie hilft Erwachsenen mit Dysarthrie oder Sprechapraxie, im Alltag verstanden zu werden.
2. Ihre Stimme ist ein Gesundheitsdatum (Art. 9 DSGVO). Deshalb fragen wir deutlich um Erlaubnis, bevor etwas gespeichert oder gesendet wird.
3. Ohne Cloud-Erlaubnis verarbeitet die App Ihre Sprache nur auf dem Gerät.
4. Mit Cloud-Erlaubnis wird Ihre Sprache im Arbeitsspeicher eines Servers in Deutschland verarbeitet und nicht gespeichert.
5. Aufnahmen und Korrekturen werden nur mit Erlaubnis gespeichert. Sie können alles löschen.
6. Keine Werbung, kein Tracking, keine Analyse-Dienste.
7. Sie können jede Erlaubnis jederzeit widerrufen. Danach löschen wir die betroffenen Daten.

Die vollständige Fassung folgt vor der Pilotnutzung (Rechtsberatung und DPO-Prüfung stehen aus).
''';

const String termsText = '''
Nutzungsbedingungen (Entwurf)

1. Unison Voice ist ein Forschungsprototyp für Erwachsene ab 18 Jahren mit Dysarthrie oder Sprechapraxie.
2. Die App ersetzt keine Therapie und stellt keine Diagnose.
3. Die App darf nicht in Notfällen und nicht für rechtlich bedeutsame Erklärungen genutzt werden.
4. Die Erkennung kann falsch sein. Prüfen Sie den Satz vor der Ausgabe (Modus 2 ist voreingestellt).
5. Die synthetische Stimme ist als künstlich erkennbar.
6. Missbrauch (z. B. Beleidigungen, rechtswidrige Inhalte) ist untersagt.
7. Sie entscheiden, welche Daten gespeichert werden. Widerruf ist jederzeit möglich.
''';
