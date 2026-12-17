# Fortnite emote wheel for GTA VI

Hold a button, pick an emote, dance. The wheel plays Fortnite's dances with their music on your character in GTA VI (the Xbox Series version, run on PC), and nearby people can join in.

This repository holds **only source code**. There are no animations, music, icons or game files in it: the scripts convert the emotes out of **your own Fortnite install** and put them into **your own copy of GTA VI**.

## Controls

| | Controller | Keyboard |
|---|---|---|
| Open the wheel | hold D-pad left | hold Z |
| Pick | left stick | mouse, WASD or 1-8 |
| Turn the page | LB / RB | Q / E |
| Start | let go | let go |
| Stop | walk away | walk away or X |
| Nearby people join in | R3 | # |
| Only nearby people dance | | ] |

Some emotes (Get Griddy, TV Off, ...) keep going while you walk forward.

## What you need

- GTA VI running on PC. Any launcher that VISE works with is fine: [VODKA](https://github.com/skuza-oss/vodka), larp, victory, aura and about 40 others
- [VISE](https://github.com/letilav0/VISE), the script loader, installed into the folder of your launcher


## Set it up
**Extract the zip in any folder and run the install.cmd (read the included readme.txt if theres any confusion)** 

## Building it yourself
**Requirements:**
- [SixNG](https://github.com/holdmysocks/SixNG) and [OpenRage](https://github.com/ragetools/openrage): they read and patch GTA VI's archives
- [Python 3.11 or newer](https://www.python.org/downloads/), [Git](https://git-scm.com/downloads) and the [.NET 10 SDK](https://dotnet.microsoft.com/download)
- `radadec.exe` from [RadA-Decoder](https://github.com/GhostScissors/RadA-Decoder/releases), for the music. Newer Fortnite music is in a format that only this tool opens
- Recommended: [FModel](https://github.com/4sval/FModel) ([fmodel.app](https://fmodel.app)), see below
**1. Get the code and build the exporter**

```powershell
pip install -r requirements.txt
powershell -ExecutionPolicy Bypass -File exporter\setup.ps1
```

`setup.ps1` downloads [CUE4Parse](https://github.com/FabianFG/CUE4Parse), the library FModel is built on, and compiles the exporter.

**2. Tell it where everything is**

Copy `config.example.json` to `config.json` and fill in your folders. Write every `\` twice.

| Setting | What goes in |
|---|---|
| `fortnite` | **The link to your Fortnite install**: the folder `...\Fortnite\FortniteGame\Content\Paks`. Not sure where it is? Epic Games Launcher > Library > the three dots on Fortnite > Manage > the folder icon next to Installation, then go into `FortniteGame\Content\Paks` |
| `unreal_version` | Unreal version of the current Fortnite. `GAME_UE6_0` at the moment |
| `aes_url` | Where the keys come from (next section) |
| `mappings_url` | Where the mappings come from (next section) |
| `use_fmodel` | `yes`: use FModel's keys, mappings and decoders when the links don't answer |
| `streamed_files` | `no` is right for nearly all emotes. `yes` also reads the files Fortnite streams from the internet; the first start then takes many minutes |
| `gta6` | The folder with `game_scarlett_master.exe` and `anim.rpf` |
| `launcher` | The folder of your launcher, where you installed VISE (the one with `vise_core.dll` in it) |
| `sixng`, `openrage` | The path of `sixng.exe` and `openrage-cli.exe` |
| `font` | Empty: Fortnite's own font, taken from your install. Or the path of any other .ttf / .otf |
| `work` | Where converted files go |

**3. Put `radadec.exe` into `work\tools`** (make the folder if it isn't there). If you have FModel and can play Fortnite sounds in it, you can skip this: its copy is found by itself.

**4. Read your copy of GTA VI** (once, 5 to 10 minutes)

```powershell
python emotes.py setup
```

## Keys and mappings

Fortnite's files are encrypted, and their layout changes with every update. To open them you need two things:

- **AES keys**, which unlock the files: <https://uedb.dev/svc/api/v1/fortnite/aes>
- **Mappings** (`.usmap`), which describe the layout: <https://uedb.dev/svc/api/v1/fortnite/mappings>

These are the same addresses FModel gets them from. The exporter downloads both by itself every time it starts, so there is nothing to copy by hand and it works **without FModel**. If an address ever changes, put the new one into `config.json`; the answer has to look like this:

```text
keys:      { "mainKey": "0x...", "dynamicKeys": [ { "guid": "...", "key": "0x..." } ] }
mappings:  { "mappings": { "ZStandard": "https://.../name.usmap" } }
```

**FModel is still recommended.** It lets you browse Fortnite's files, find emote ids and look at an animation before you convert it. It is also the fallback: if the links are down, the exporter uses the keys and mappings FModel saved last time.

## Add emotes

Every emote has an id such as `EID_Floss`. [emotes.txt](emotes.txt) lists about 200 that work. In FModel you find them under `Athena/Items/Cosmetics/Dances`, or search by name:

```powershell
exporter\bin\Release\net10.0\FortniteExport.exe find floss
```

Convert some, then install them with the game closed:

```powershell
python emotes.py add EID_Floss EID_MustardRocket
python emotes.py install
```

`python emotes.py add @emotes.txt` converts the whole list. That takes a few hours. Emotes you add later go behind the ones you have.

## Settings

Open `scripts\lib\emotewheel_settings.luau` in your launcher's folder with Notepad. Everything is explained in the file. Restart the game after saving it.

- other buttons and keys for everything, with PlayStation or Xbox names
- two-button combos (`Open=DPAD_DOWN+A`) and sequences (`Open=DPAD_RIGHT>DPAD_UP`)
- music on or off, volume
- dance speed, for all emotes or just one
- how many people join in, from how far, and whether story characters do

## Undo

```powershell
python emotes.py uninstall
```

`install` keeps your untouched archive as `anim.rpf.orig` (another 4.4 GB), and `uninstall` puts it back. Don't delete that file. Run `uninstall` before you update the game.

## How it works

| Folder | What it does |
|---|---|
| `exporter` | C#. Finds an emote in Fortnite and writes its animation, montage, icon and sounds |
| `converter` | Python. Moves the animation onto GTA VI's skeleton, encodes it the way the game does, and writes it into one of the game's own dance clips without changing the size of anything |
| `wheel` | The Luau script for VISE, its artwork and the builder |
| `tests` | Plays the finished wheel script against a fake game, no GTA needed |

GTA VI has no free slots for new animations that a script could use, so the dances **replace dances of the people in the game**. Some passers-by will floss.

`converter\verify.py` runs the game's own decoding steps on every frame of every dance. A mistake there crashes the game, so `add` stops if it finds one.

## Good to know

- **Props are not included.** The script can show objects in your hands (`wheel/props.json`), but Fortnite's props need models built into the game's archives, and that part isn't here.
- **Works together with the Spider-Man web shooters.** Both mods keep their animations in the folder `fortnite_mods` next to the game, so you can install and uninstall them in any order.
- **After a Fortnite update** the exporter may stop working until the keys and mappings are out, usually within hours. If it still fails, get a newer CUE4Parse: `exporter\setup.ps1 -Commit master`
- **After a GTA VI update** delete `work\sixng`, `work\data` and `work\skeleton.glb`, then run `setup` and convert the emotes again.

| Problem | Try this |
|---|---|
| `no Fortnite files in ...` | The path in `fortnite` has to end in `Content\Paks`, with every `\` written twice |
| `nothing could be opened` | The keys are older than your Fortnite. Wait for the new ones, or update Fortnite |
| `conversion from RADA failed` | `radadec.exe` is missing in `work\tools` |
| `NO SLOT` | The emote is too long for the dance clips that are still free |
| The wheel doesn't open | Look for lines with `emotewheel` in `vise.log` in your launcher's folder |

Set the environment variable `EMOTE_DEBUG` to `1` to see the exporter's full error messages.

## Licence and credits

The code is under the [GNU GPL v3](LICENSE). `converter/zcd.py` is a Python port of the animation reader in [SixNG](https://github.com/holdmysocks/SixNG) (GPL-3.0).

Thanks to the people behind CUE4Parse, FModel, SixNG, OpenRage, VISE, VODKA, RadA-Decoder and [vgmstream](https://github.com/vgmstream/vgmstream).

Not affiliated with Epic Games or Rockstar Games. Fortnite and its emotes belong to Epic Games, Grand Theft Auto VI belongs to Rockstar Games. Please don't share converted emotes, music or game files.
