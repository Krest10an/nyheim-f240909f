# Live styring av Hotellrom-TV

TV-siden (`index.html`) kan styres fra Android-appen **Nyheim Styring** (fanen *Hotellrom-TV* og *Meny*).
Appen lagrer i `nils-styring.json` på Google Disk:

- `meny` – middag per dato (samme meny som Nils-appen)
- `tvSkjerm` – `velkomstTekst`, `dagensBeskjed`, `kortSek` (15–180, standard 40), `skjulteKort`
  (`dinner, fact, buddy, spa, welcome, nisse, hint, vits, nils`), `musikkAv`, `pauseModus`, `pauseTekst`

## Hvorfor trengs et engangsoppsett?

Nettleseren på TV-en kan **ikke** hente Google Disk-lenken direkte: `drive.google.com/uc?export=download&id=…`
og `drive.usercontent.google.com/download` sender ingen CORS-header (testet fra `https://krest10an.github.io` → «Failed to fetch»).
Løsningen er et lite, skrivebeskyttet Google Apps Script som leverer samme fil som JSON/JSONP.

## Oppsett (1 gang, ca. 2 minutter, som Kristian i script.google.com)

1. Nytt prosjekt → lim inn `styring/Code.gs`.
2. **Distribuer → Ny distribusjon → Nettapp**: *Kjør som:* **Meg**, *Hvem har tilgang:* **Alle** → Distribuer → godkjenn Disk-tilgang.
3. Kopier nettapp-adressen (`https://script.google.com/macros/s/…/exec`).
4. Åpne **én gang** i TV-nettleseren: `https://krest10an.github.io/nyheim-f240909f/?styring=<adressen>`
   (lagres i nettleseren; `?styring=av` fjerner den). Alternativt legges adressen i `STYRING_URL_DEFAULT` i `index.html` (commit).

TV-en henter styringen ca. hvert minutt (`fetch`, og ved CORS-/nettfeil automatisk JSONP via script-tag), husker siste gyldige konfig i
`localStorage` og faller tilbake på standardinnholdet i `index.html` hvis filen mangler eller er ugyldig.
