# KOMPASS 1.8.0 – NEXT LEVEL / 2035

**Basis:** KOMPASS 1.7.5 KI-Wiederherstellung (komplettes Quellprojekt).
**Build:** 186 · **Bundle-ID:** `de.kompass.privat.app` (unverändert).

## Was neu ist

- **Lebendige Theme-Welten:** alle sieben bestehenden Hintergründe bleiben erhalten, mit langsamen, energiesparenden Farblichtern und themaabhängigem Orbital-Kompass.
- **Interaktiver KOMPASS:** Tippen auf den Kompass öffnet den Vollbild-Fokusraum für die angezeigte Aufgabe.
- **Fokusraum:** 3/5/10/20-Minuten-Timer, Pause/Fortsetzen, der nächste Teilschritt, optionaler Weg zur bewährten Schrittplanung und bewusster Aufgabenabschluss; kein automatisch ausgelöster Abschluss beim Ende des Timers.
- **Kalender:** Wochenleiste mit Terminmarkierungen, Tageszeitleiste, neues Termin-Detail-Layout mit Datum, Notizen und verknüpften Aufgaben/Gedanken. Bearbeitungs-, Import-, Erinnerungs-, Verknüpfungs- und Löschfunktion bleiben über bestehende Editoren erhalten.
- **Erledigt-Moment:** Mini-Konfetti, Leuchtkarte und optional Haptik bei **echten** Abschlüssen über `AppState.completeTask`; auch verknüpfte Aufgaben, Routinen und alte Bearbeitungsansichten sind erfasst. Beim Rückgängig-Machen keine Belohnung, bei übersprungenen Routinen ebenfalls nicht.
- **Effekte & Belohnungen:** Schalter unter **Heute → Mein Raum → Effekte & Belohnungen**. Die Einstellung „Bewegung reduzieren“, Stromsparmodus, inaktive App und ruhige Darstellung schränken Bewegungen ein. Belohnungseffekt vorführbar, ohne eine Aufgabe zu ändern.

## Gesichert unverändert

- `LocalCompanion.swift`: unverändert gegenüber 1.7.5 – einschließlich Groq, Gemini, lokaler KI, API-Keychain-Kennungen und Chat-Datenschlüssel.
- `KOMPASSApp.swift`, `TaskCoach.swift`, `ThoughtsView.swift`, `AppleCalendarImportView.swift`, `BackupView.swift`, `RemindersView.swift`: unverändert gegenüber 1.7.5.
- `Model.swift`: nur **Erledigt-Ereignis** nach erfolgreichem Abschluss hinzugefügt; Datenschema, IDs, UserDefaults-Namen und Routine-Rechenregeln unverändert.
- `project.yml`: nur Version 1.8.0 und Build 186, Bundle-ID und App-Icon-Konfiguration unverändert.

## Installation mit dem iPhone

1. Vor dem Update JSON-Backup in KOMPASS exportieren und alte IPA behalten.
2. ZIP **nicht entpacken**; als eine Datei in das GitHub-Repository-Hauptverzeichnis hochladen.
3. GitHub **Actions → KOMPASS ZIP automatisch importieren → Run workflow**. Dabei ZIP `KOMPASS-1.8.0-Next-Level-2035-Quellprojekt.zip` auswählen lassen.
4. Gewohnten GitHub-IPA-Build starten; bestehende App **aktualisieren statt löschen** (SideStore).

## Testplan auf dem iPhone

- [ ] GitHub Actions Import/IPA-Build grün.
- [ ] Alt-Daten da: Aufgaben, Routinen, Termine, Arzt-Notizen, Gedanken, Backups.
- [ ] Groq und Gemini vorhanden und jeweils ein Test-Chat erfolgreich; alte Schlüssel und Chats erhalten.
- [ ] Theme Aurora/Zen/Noir/Sunset/Forest/Lavender/Mono – jeweils Design + optionaler App-Icon-Wechsel.
- [ ] Lebendige Lichter animiert / in Stromsparmodus oder bei „Bewegung reduzieren“ ruhig.
- [ ] Startseiten-Kompass zeigt Fokusraum für passende Aufgabe.
- [ ] Fokus-Timer starten/pausieren/fortsetzen/abbrechen; keine unfreiwillige Erledigung.
- [ ] Teilschritt markieren; im Aufgabenmodell gespeichert.
- [ ] Belohnung für normale Aufgabe/Routine, nicht für Rückgängig/Überspringen.
- [ ] „Belohnung ausprobieren“ und Schalter für Effekte/Vibration prüfen.
- [ ] Termin im Kalender öffnen, bearbeiten, verknüpfte Inhalte bearbeiten, Apple-Kalender-Import und jährlichen Geburtstag prüfen.
- [ ] App nach Abschluss und Neustart: alle Daten weiterhin vorhanden.

**Prüfstatus vor dem Versand:** ZIP-Integrität, Swift-Syntax und Dateivergleich geprüft. **Kein Xcode- oder iOS-Gerätetest in dieser Umgebung möglich.**
