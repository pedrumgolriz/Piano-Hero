<p align="center">
  <img src="docs/icon.png" alt="PianoHero App Icon" width="148" />
</p>

<h1 align="center">PianoHero</h1>

<p align="center">
  <strong>An arcade-inspired piano trainer &amp; rhythm game for macOS and iOS with real-time Bluetooth MIDI, LED key lights, automatic fingerings, and live Grand Staff sheet music.</strong>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT" /></a>
  <img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/macOS-15%2B-blue.svg" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/iOS-18%2B-brightgreen.svg" alt="iOS 18+" />
  <a href="https://www.buymeacoffee.com/expressed"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Tip%20Jar-FFDD00?logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee" /></a>
</p>

---

PianoHero turns any Bluetooth MIDI piano—especially light-up keyboards like **The ONE Piano COLOR**—into an interactive arcade stage and structured practice studio. Play along on a 3D falling-notes highway or flip instantly to a live scrolling **Grand Staff** sheet music view, with **71 public-domain classical, ragtime, and traditional songs** bundled out of the box and drag-and-drop support for your own `.mid` and `.musicxml` / `.mxl` files.

---

## Screenshots

### Arcade-style Select Song Menu
![Select Song Menu](docs/screenshots/select-song.png)

### 3D Falling-Notes Highway & Play Mode
![Play Mode Highway](docs/screenshots/highway-play.png)

### Practice Mode with Automatic Hand & Finger (1–5) Guides
![Practice Mode with Finger Guides](docs/screenshots/practice-fingers.png)

### Real-Time Grand Staff Sheet Music Mode (`HIGHWAY | SHEET` Toggle)
![Grand Staff Sheet Music Mode](docs/screenshots/sheet-music-mode.png)

### Career Tour Mode (6 Venues • 30 Gigs • 150 ★)
![Career Mode](docs/screenshots/career-mode.png)

### Stage Results
![Stage Results](docs/screenshots/stage-results.png)

### Learning Mode (5 Units • 12 Interactive Lessons)
![Learning Mode Curriculum](docs/screenshots/learning-mode.png)

### Learning Lesson with the Two-Hand Finger Guide
![Learning Lesson with Two-Hand Finger Guide](docs/screenshots/learning-hands.png)

### 256-Voice Piano Sound Picker (Auto per Song • Quick Presets • Dual Layer)
![Piano Sound Picker](docs/screenshots/sound-picker.png)

### Multiple Player Profiles & Shared Song Leaderboard Rankings
![Player Profiles and Shared Rankings](docs/screenshots/profiles.png)

### Turn-Based Versus Mode (Pass-and-Play for 2–4 Players)
![Versus Mode Setup](docs/screenshots/versus-mode.png)

---

## Features

- **Bluetooth BLE MIDI & Smart LED Key Lights**
  - Native CoreBluetooth BLE MIDI support for **The ONE Piano COLOR** and generic Bluetooth MIDI keyboards.
  - Lights up physical piano keys in real time for both falling notes and Practice wait-prompts, with configurable key-light protocols and LED key-offset calibration.
  - Also playable directly on macOS using your computer keyboard (white keys `A–K`, black keys `W–P`, lower octave `Z–M`, `Space` for Stage Boost).
- **Built-in Piano Voice Switcher (256+ Voices)**
  - Native SysEx voice control for **The ONE Piano COLOR** (`TOC` 256-voice table plus `TOK`, `TON`, `TOP`, `TOP3`, `TOPP`), with a searchable **Sound Picker**, quick presets, **Dual Layer** sound stacking (e.g., Piano + Strings), live active-tone readback, and instant single-packet All-LEDs-Off resets.
  - **Auto per Song** automatically picks a fitting built-in voice for each piece (e.g., Honky-Tonk for ragtime, Harpsichord for Baroque, Church Organ for organ works, Strings for orchestral overtures) with per-song overrides or manual lock.
- **Learning Mode (5 Units • 12 Interactive Lessons)**
  - Step-by-step beginner curriculum from Middle C and 5-finger position through left-hand bass, two hands together, essential chords, thumb-under scales, and Grand Staff reading—complete with LED key lighting, demo playback, saved progress, and **Bridge Songs** that jump straight into real pieces in Practice Mode.
- **Three Song Modes: Listen, Practice, and Play**
  - **Listen Mode:** Hear any song played back at 50%, 75%, or 100% speed—automatically routing MIDI playback through your connected piano's speakers (or falling back to device audio when disconnected) while lighting up the keys.
  - **Practice Mode:** Wait-for-note learning with **Easy** (30–60s recognizable melody), **Medium** (60–90s two hands, simplified left hand), **Hard** (60–90s full two-hand arrangement), and a **Full Song** toggle. Includes **Strict Chord Mode**, **A–B Loop** with progress-bar scrubbing, **Auto-Ramp Speed Trainer** (+5% per clean pass), and encouraging progress kept separate from Play Mode high scores and stars.
  - **Play Mode:** Full-song rhythm gameplay with a **1–2–3–4 Count-In**, optional **Metronome Click**, **Stage Meter**, **Combo Multiplier**, **Stage Boost**, and 5-star stage results.
- **Visual Two-Hand Finger Guide & Sheet Fingerings**
  - Two top-down illustrated hands (**Amber** Left `5–4–3–2–1`, **Cyan** Right `1–2–3–4–5`) docked above the keyboard light up the exact fingers to press for single notes and chords across Learning, Practice, Play, and Listen modes, while `1`–`5` finger numbers stay on **Grand Staff** sheet music.
- **Instant `HIGHWAY | SHEET` Player Toggle**
  - Switch mid-song between the 3D Arcade highway and a live scrolling **Grand Staff** (Treble + Bass clefs, ledger lines, accidentals, stems, and fingerings) synced 1:1 with the keyboard and LEDs.
- **Multiple Player Profiles & Shared Song Leaderboards**
  - Create and switch between multiple player profiles (custom name, avatar emoji, and accent color), each with isolated **Career Mode** progress, **Learning Mode** completion, **Daily Practice Streak**, and personal bests.
  - **Shared All-Profiles Leaderboards** crown the #1 scorer on every song across all profiles right in the song list, stage results (with "NEW #1!" dethrone callouts), and an overall **Rankings** tab.
- **Turn-Based Versus Mode (Pass-and-Play)**
  - Pick **2–4 players**, choose any song (or tap **Random Song!**), and battle back-to-back in **60s Showdown** or **Full Song** mode with turn handoff screens ("Pass the Bench" + Score to Beat), per-turn recaps, and a final podium comparison table.
- **Career Tour Mode (60s Gigs) & Band Profile**
  - 6 tiered venues (*Basement Practice → Coffeehouse Acoustic → Ragtime & Parlor Lounge → Romantic Theater → Symphony Hall → Carnegie Encore*) with 30 **60-second gigs** (automatically focusing on each song's most recognizable section), Encore unlocks, Fan/Rank progression, and a **Band Profile** tracking your daily practice streak, 7-day activity chart, and recent sessions.
- **Any-Song Transpose & Hand Isolation**
  - Shift any song from `-6` to `+6` semitones on the fly and isolate **Right Hand**, **Left Hand**, or **Both**.
- **Drag-and-Drop Sheet Music Import**
  - Import any `.mid`, `.midi`, `.musicxml`, `.xml`, or `.mxl` file by dragging it onto the window or using **Import Sheet**.

---

## Quick Start & Build Instructions

### Prerequisites
- **macOS 15+** with **Xcode 16+**
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** (optional—only needed if you modify `project.yml`):
  ```bash
  brew install xcodegen
  ```

### Build & Run
1. **Clone the repository:**
   ```bash
   git clone https://github.com/pedrumgolriz/Piano-Hero.git
   cd Piano-Hero
   ```
2. **Open `PianoHero.xcodeproj` in Xcode** (or regenerate it with `xcodegen generate`).
3. **Configure Signing (for running on your own iPhone/iPad or signed Mac build):**
   - Select the **PianoHero** target → **Signing & Capabilities**.
   - Change **Bundle Identifier** from `com.example.pianohero` to your own reverse-domain identifier (e.g. `com.yourname.pianohero`).
   - Pick your own **Team** (a free personal Apple ID works for local device testing).
4. **Select your destination** (*My Mac*, *iOS Simulator*, or your connected *iPhone / iPad*) and press **⌘R (Run)**.

### Connecting a Bluetooth MIDI Piano
1. Power on your Bluetooth MIDI keyboard (e.g. **The ONE Piano COLOR**) and ensure it isn't currently connected to another device.
2. In PianoHero, click **Connect Piano** in the top bar, tap **Scan**, and select your keyboard.
3. Open **Settings (⚙)** to choose your key-light protocol and adjust the **LED Key Offset** if your keyboard uses a different note-to-LED mapping.

---

## Bundled Public-Domain Library (71 Songs)

This open-source repository bundles **72 verified public-domain compositions** across **Classical** (69), **Ragtime** (Scott Joplin, 2), and **Traditional** (1)—including works by Bach, Beethoven, Mozart, Chopin, Liszt, Debussy, Tchaikovsky, Schubert, Schumann, Brahms, Satie, Pachelbel, Vivaldi, Grieg, Mendelssohn, Rossini, Strauss II, Bizet, Mussorgsky, Rimsky-Korsakov, Albéniz, Rachmaninoff (pre-1902 works), Ravel (*Jeux d'eau*, 1901), and Scott Joplin.

No copyrighted modern songs are included in this repository.

---

## Where to Get More Songs (MIDI & MusicXML)

Want to play popular songs, movie soundtracks, video game themes, or more classical pieces? PianoHero supports dragging and dropping any standard **`.mid` / `.midi`** or **`.musicxml` / `.mxl`** file straight into the app!

Here are great places to find public-domain or legally licensed MIDI and MusicXML files:

| Source | Best For | Formats | Link |
| --- | --- | --- | --- |
| **Mutopia Project** | Free public-domain classical sheet music | MIDI, MusicXML, PDF | [mutopiaproject.org](https://www.mutopiaproject.org/) |
| **IMSLP (Petrucci)** | Massive public-domain classical archive | MIDI, MusicXML, PDF | [imslp.org](https://imslp.org/) |
| **Piano-MIDI.de** | Expressive solo piano classical performances | MIDI | [piano-midi.de](https://www.piano-midi.de/) |
| **Classical Archives** | Huge classical piano MIDI library | MIDI | [classicalarchives.com](https://www.classicalarchives.com/) |
| **MuseScore** | Community & licensed popular, film, anime & classical arrangements | MusicXML (`.mxl`), MIDI | [musescore.com](https://musescore.com/) |
| **BitMidi** | Rock, Pop, 80s/90s, and Film MIDI catalog | MIDI | [bitmidi.com](https://bitmidi.com/) |
| **VGMusic** | Video game music arrangements | MIDI | [vgmusic.com](https://vgmusic.com/) |
| **Musicnotes** | Officially licensed popular, film & Broadway arrangements | Digital Sheet Music | [musicnotes.com](https://www.musicnotes.com/) |

> **Tip:** To add a song permanently to your local personal build, drop the `.mid` file into `PianoHero/Resources/Songs/` and add an entry to `catalog.json`, or simply drag-and-drop it into the running app to save it under **Imported**.

---

## Credits

**PianoHero** was created, designed, and developed solely by:

- **Pedrum Golriz** — Creator, Designer & Developer
- **Grok Bot** — Co-Designer & Developer

*(Sole developers and designers of PianoHero.)*

---

## Support / Tip Jar

If PianoHero helps you learn a song or brings your light-up keyboard to life, consider leaving a tip in the jar:

<p align="center">
  <a href="https://www.buymeacoffee.com/expressed" target="_blank">
    <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="54" />
  </a>
</p>

Direct link: **[buymeacoffee.com/expressed](https://www.buymeacoffee.com/expressed)**

---


### Third-Party Open-Source Attribution

- **[open-one-piano](https://github.com/vhorvath2010/open-one-piano)** (MIT License) — Bundled tone tables (`PianoHero/Resources/tones.json`) and SysEx protocol reference for built-in voice switching and LED control on The ONE Piano COLOR.

### Bundled MIDI Attribution

While the **PianoHero** Swift application code is licensed under the **MIT License**, several bundled public-domain classical MIDI performances are sourced from [piano-midi.de](https://www.piano-midi.de/) by **Bernd Krueger** and are redistributed under the [Creative Commons Attribution-ShareAlike 3.0 Germany (CC BY-SA 3.0 DE)](https://creativecommons.org/licenses/by-sa/3.0/de/deed.en) license. Those MIDI files remain under CC BY-SA 3.0; all other code and original assets in this repository are MIT-licensed.

## License & Legal Disclaimer

### MIT License
PianoHero is free and open-source software released under the **[MIT License](LICENSE)** — you are free to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the software.

### No Warranty & Limitation of Liability
> **THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.**

### Trademarks & Third-Party Content
- All product names, hardware names, and trademarks mentioned are the property of their respective owners; PianoHero is an independent open-source project with no affiliation or endorsement.
- Users are solely responsible for ensuring they have the legal rights or licenses to any third-party MIDI or MusicXML files they import into the application.
