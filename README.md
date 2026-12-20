# Fortnite emote wheel for GTA VI (extended)

Hold a button, pick an emote, dance. The wheel plays Fortnite's dances with their music on your character in GTA VI (the Xbox Series version, run on PC), and nearby people can join in.

This is a fork of [dreddsy/GTA-6-Emotes](https://github.com/dreddsy/GTA-6-Emotes). It keeps the 233 emotes of release 1.1.0 and adds hundreds more behind them. What is different is listed [below](#what-this-fork-changes).

## Controls

| | Controller | Keyboard |
|---|---|---|
| Open the wheel | hold D-pad left | hold Z |
| Pick | **right stick** | mouse, WASD or 1-8 |
| Turn the page | LB / RB (L1 / R1) | Q / E |
| Start | let go | let go |
| Stop | walk away | walk away or X |
| Nearby people join in | R3 | # (UK layout) |
| Only nearby people dance | | ] |

- While the wheel is open, the right stick picks and the camera stays still, and the game is not slowed down.
- Walking emotes have an arrow next to their icon. Hold forward to walk with them, let go to dance on the spot. Any other direction stops them.
- `Open2` in the settings is a second button that opens the wheel as well (off at first).
- Every button can be changed in `scripts\lib\emotewheel_settings.luau` in your launcher's folder (open it with Notepad, restart the game after saving). You can also set combos (`Open=DPAD_DOWN+A`), sequences (`Open=DPAD_RIGHT>DPAD_UP`), music on or off, volume, dance speed, and how many people join in and from how far.

## What you need

- GTA VI running on PC, with a launcher that [VISE](https://github.com/letilav0/VISE) works with ([VODKA](https://github.com/skuza-oss/vodka), larp, victory, aura and about 40 others), and VISE installed into the launcher's folder
- Fortnite installed (the dances and their music are read out of your own copy, nothing of it is in this repository)
- [Python 3.11 or newer](https://www.python.org/downloads/), [Git](https://git-scm.com/downloads) and a [.NET SDK](https://dotnet.microsoft.com/download), version 10 or newer
- [SixNG](https://github.com/holdmysocks/SixNG) and [OpenRage](https://github.com/ragetools/openrage) (`openrage-cli.exe` with its `gta6_names` folder next to it)
- `radadec.exe` from [RadA-Decoder](https://github.com/GhostScissors/RadA-Decoder/releases), for the music
- About 10 GB free: the untouched `anim.rpf` is kept as `anim.rpf.orig` (4.4 GB), and the converted music takes another 2 to 5 GB

## Build and install

**1. Get the code and build the exporter**

```powershell
pip install -r requirements.txt
powershell -ExecutionPolicy Bypass -File exporter\setup.ps1
```

**2. Settings.** Copy `config.example.json` to `config.json` and fill in your folders. Write every `\` twice.

| Setting | What goes in |
|---|---|
| `fortnite` | `...\Fortnite\FortniteGame\Content\Paks` |
| `gta6` | the folder with `game_scarlett_master.exe` and `anim.rpf` |
| `launcher` | your launcher's folder (the one with `vise_core.dll`) |
| `sixng`, `openrage` | the paths of `sixng.exe` and `openrage-cli.exe` |
| `work` | where converted files go (a few GB) |

The other settings (`unreal_version`, `aes_url`, `mappings_url` ...) are explained in [the original README](https://github.com/dreddsy/GTA-6-Emotes#readme). Put `radadec.exe` into `work\tools`.

**3. Read your copy of GTA VI** (once, about 10 minutes): `python emotes.py setup`

**4. If you already have release 1.1.0 installed**, take its 233 emotes over, so the new ones go behind them and nothing of the old wheel is lost:

```powershell
python emotes.py adopt "C:\path\to\the extracted\EmoteWheel-GTA6"
```

**5. Add emotes.** Fortnite's names and ids, one emote per line, with a tag that says whether it is a dance:

```powershell
exporter\bin\Release\net10.0\FortniteExport.exe list > emotes.tsv
python emotes.py add EID_Floss EID_JubiSlide
python emotes.py add @emotes.txt
```

`emotes.txt` lists the ids that are known to work. The ones you add later go behind the ones you have.

**6. Install, with the game closed:** `python emotes.py install`. The script and its files go into your launcher's `scripts` folder, and the dances into `anim.rpf`. A dance that the game's own packing can't fit back into its place is left out, with a line that names it.

**Or all of it in one go:** run `BUILD.cmd`. It downloads SixNG, OpenRage and RadA-Decoder into `tools\bin`, asks for your GTA VI and launcher folders, then reads the game, converts everything in `emotes.txt` and installs it (one to two hours).

**Undo:** `python emotes.py uninstall` puts the untouched `anim.rpf` back and removes the wheel. Run it before you update the game.

## What this fork changes

- **Many more emotes.** The wheel's list is split over several files in `scripts\lib` (`emotewheel_list1.luau` ...), because VISE loads no script over 256 KB. The texts are in `emotewheel_texts.luau`.
- **More room for dances.** Besides the dances of people standing (`clip_stand`) the dances of people leaning on a bar or a railing (`clip_lean`) are used as well.
- **Dances that find no room** are tried again:
  1. starting with their loop (no intro);
  2. on the spot (no walking);
  3. at 15 frames a second instead of 30, which is about half the size.
- **`adopt`** takes over the emotes of an installed release: dances, icons, music, faces and props.
- **Exporter**: `export` takes many ids at once, and Fortnite is opened only once for all of them. `list` writes every emote with its name and tags. Names with accents come out right.
- **Controller**: the right stick picks on the wheel, the left stick stays free, and the game does not slow down while the wheel is open.
- **Faces and better NPC sync** of release 1.1.0 are in the template.

## Good to know

- GTA VI has no free places for new animations, so the dances **replace the dances of people in the game**. Dancers in clubs and people leaning at a bar may do Fortnite emotes.
- Only the emotes taken over from release 1.1.0 have their props (the taco, the trombone ...). The added ones are danced without props.
- Some emotes play at 15 frames a second (see above). They look a little less smooth.
- If something goes wrong, the log is `vise.log` in your launcher's folder. Look for lines with `emotewheel`.
- After a GTA VI update, delete `work\sixng`, `work\data` and `work\skeleton.glb`, then run `setup` and convert the emotes again.

## Licence and credits

The code is under the [GNU GPL v3](LICENSE), like the original. `converter/zcd.py` is a Python port of the animation reader in [SixNG](https://github.com/holdmysocks/SixNG) (GPL-3.0).

All the work this is built on is by [dreddsy](https://github.com/dreddsy) and the people behind CUE4Parse, FModel, SixNG, OpenRage, VISE, VODKA, RadA-Decoder and vgmstream. Credit to @ponyraee on Twitter for the animations of the two scrapped emotes 7 Rings and Tunak Tunak Tun.

Not affiliated with Epic Games or Rockstar Games. Fortnite, its emotes and their music belong to Epic Games and the music's owners, Grand Theft Auto VI belongs to Rockstar Games. This repository has no game files, converted emotes or music in it. Please don't share them.
