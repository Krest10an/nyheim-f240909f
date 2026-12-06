# Hotell Nyheim-kiosk på gammel mini-PC

Kjør Debian 13 «trixie» i kioskmodus, så velkomstskjermen vises i fullskjerm over HDMI på gjeste-TV-en. Maskinen starter siden av seg selv etter strømbrudd og hver natt kl. 04:00. Den slår **ikke** TV-en av eller på — gjestene gjør det selv.

Anbefalt maskin: minst 2 GB RAM (4 GB er mer behagelig). Bytt gjerne den gamle harddisken med en liten 2,5-tommers SATA-SSD, så går nattstarten raskere. Det er ikke nødvendig for at siden skal virke.

## 1. Last ned Debian

Hent **netinst**-bildet for 64-bit PC (amd64) fra den offisielle siden:

https://www.debian.org/download

Der ligger Debian 13 (trixie). Filen heter typisk `debian-13.8.0-amd64-netinst.iso` (ca. 760 MB). Du trenger internett under installasjonen.

## 2. Skriv ISO-filen til en minnepinne

Bruk [balenaEtcher](https://etcher.balena.io/) eller [Rufus](https://rufus.ie/) (i Rufus: «DD-avbildning» hvis du blir spurt). Minnepinnen blir slettet.

## 3. BIOS på ASUS VivoPC

- Avslutt Windows, sett i minnepinnen og slå på.
- **Esc** åpner vanligvis oppstartsmenyen. **F2** eller **Del** åpner BIOS.
- Velg minnepinnen som oppstartsenhet.
- Debian støtter Secure Boot, så den kan stå på. Slå den av i BIOS bare hvis installasjonen ikke starter.
- Finn innstillingen som heter noe i retning **Restore on AC Power Loss** / **AC Power Recovery** og sett den til **Power On**. Da starter PC-en av seg selv etter strømbrudd.

Lagre og start på nytt.

## 4. Installer Debian (uten skrivebord)

Følg installasjonsveilederen. Velg norsk språk og tastatur, tidssone Oslo, og ethernet hvis kabelen er i (trådløst kan også settes opp her).

Når du kommer til **disken**: bruk hele disken (styrt partisjonering er greit). Alt på disken blir slettet.

Når du blir bedt om brukere:

- Sett et root-passord du husker.
- Lag en vanlig bruker (for eksempel `kristian`) til vedlikehold.

På skjermbildet **Programvarevalg** / *Software selection*:

- **Fjern merket** ved «Debian desktop environment» og GNOME (og andre skrivebord).
- **Kryss av** «standard system utilities» og gjerne «SSH server».
- Ikke kryss av for utskriftsserver og lignende.

Fullfør og ta ut minnepinnen når maskinen ber om omstart.

## 5. Kjør oppsettsskriptet

Logg inn som **root** på konsollen (eller via SSH) og kjør:

```bash
wget https://krest10an.github.io/nyheim-f240909f/kiosk/oppsett.sh
bash oppsett.sh
reboot
```

Har du bare den vanlige brukeren med sudo (ikke root-passord):

```bash
wget https://krest10an.github.io/nyheim-f240909f/kiosk/oppsett.sh
sudo bash oppsett.sh
sudo reboot
```

Hvis skriptet ikke ligger på nettsiden ennå, kopier `oppsett.sh` til maskinen med minnepinne og kjør `bash oppsett.sh` som root.

Trenger du trådløst nett etter installasjonen, åpne `oppsett.sh` og fyll inn `WIFI_SSID` og `WIFI_PSK` øverst før du kjører det.

Etter omstart skal siden komme opp av seg selv i fullskjerm. Første oppstart kan ta et øyeblikk mens maskinen venter på nett.

## 6. TV-en

Velg riktig HDMI-inngang på Samsung-TV-en. Sett gjerne navnet på inngangen til **PC** hvis TV-en har en slik merkelapp — da brukes ofte mindre bildebehandling og bedre tilpasning til datamaskin.

Hvis TV-en slår seg av etter en stund «uten at noen bruker den», slå av eller forleng automatisk avslutning / energisparing for den inngangen i TV-menyen. (Menypunktene varierer mellom modeller.)

Nettsiden er stille av seg selv fra 19:00 til 08:00, så musikken ikke starter om noen slår på TV-en sent eller tidlig.

## 7. Daglig bruk og vedlikehold

- **Bytte adresse:** rediger `/etc/hotell-nyheim.conf` (linjen `URL=...`) og start maskinen på nytt, eller logg inn på tty2 og kjør `pkill -u kiosk chromium`.
- **Gå ut av kioskbildet:** Ctrl+Alt+F2, logg inn som root eller den vanlige brukeren (ikke `kiosk`). Tilbake med Ctrl+Alt+F1.
- **Nattlig omstart** er kl. 04:00. Den rydder minnet og henter siste versjon av siden. Den vekker ikke TV-en.
- Av/på-knappen på PC-en slår den av som vanlig.

Hvordan du angrer hele oppsettet, står nederst når skriptet er ferdig, og i kommentarene i `oppsett.sh`.
