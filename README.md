# Fever

Fever is a tactics game for Windows and Android built with Godot 4.7.2. Move a small squad across a grid, then play a short minigame for a chance to hit, crit or miss.

## Play a battle

Tap a unit to see its movement and attack range. Tap a destination or drag the unit there. Choosing a reachable enemy moves your unit into range and opens the forecast. Confirm to start the minigame. Enemy turns and counters resolve automatically.

Forest and mountain tiles give defensive cover. Movement costs and accessible terrain depend on the unit's class. Fire beats Thunder, Thunder beats Water, and Water beats Fire.

- Double-tap a unit on its current tile to wait.
- Tap Undo to step back one action, including the enemy response. Hold it to rewind a turn.
- Open the sliders in the lower right to change the squad, replay the current map, browse maps or practice any class.

| Class | Touch controls | Keyboard |
| --- | --- | --- |
| Infantry | Swipe through gems and avoid saws | Move with WASD and hold Space to slice |
| Cavalier | Swipe to change lanes, jump or duck | A and D change lanes, W or Space jumps, S ducks |
| Flier | Tap to fly through gaps | Tap W or Space |
| Archer | Hold to charge, drag to aim and release | Aim with WASD and hold and release Space |
| Mage | Drag a gem through neighboring cells to make matches | Move with WASD and press Space to pick up or drop |
| Healer | Tap above and below in time with the hearts | Alternate W and S on the beat |

## Run from source

1. Open `project.godot` in Godot 4.7.2 and let the first asset import finish.
2. Press **F5** to run the main scene. The project uses GDScript and the Compatibility renderer.
3. Open **Squad → Practice** to try a minigame without spending a turn.

The repository includes the models, textures, portraits, animations and audio the game loads. No separate asset downloads or generation steps are required.

## Export

Install the matching Godot export templates. For Android, configure the JDK, Android SDK and a local debug keystore in [Godot's Android export settings](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html). Keep signing keys outside the repository.

Choose **Project → Export** and select **Windows** or **Android**. For command-line builds, create a `build` directory in the project root first. Run these commands from the project root with Godot on your PATH.

```sh
godot --headless --editor --import --quit
godot --headless --export-release Windows build/Fever.exe
godot --headless --export-debug Android build/Fever.apk
```

The Android command makes a debug build for playtesting. Configure your own signing key before distributing a release.

## Project layout

| Path | Contents |
| --- | --- |
| [main.tscn](main.tscn) | Entry scene |
| [scripts/](scripts/) | Battle rules, map rendering, menus, minigames, effects and sound |
| [scripts/shaders/](scripts/shaders/) | Scenery, road and battle transitions |
| [art/](art/) | Selected models, textures, animations, portraits and asset notices |
| [audio/](audio/) | Two music loops and the sound effects |

Keep Godot's `.uid` and `.import` sidecars and the `.bin` buffers paired with glTF files in version control. Godot rebuilds its local `.godot/` cache on import.

## Credits and licensing

The [MIT License](LICENSE) covers Fever's original code, shaders, scenes, documentation, artwork, icon, music and sound effects. You can use, modify and distribute these materials, including commercially, provided you keep the copyright and license notice with copies or substantial portions.

The Kenney and KayKit packs used here are [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The original pack notices are included below. The character portraits were rendered from the KayKit models.

| Creator | Included asset packs |
| --- | --- |
| [Kenney](https://kenney.nl/) | [Platformer Kit](art/platformer/License.txt), [Prototype Kit](art/prototype/License.txt), [Tower Defense Kit](art/tower-defense/License.txt) |
| [Kay Lousberg](https://kaylousberg.com/) | [Adventurers](art/kay/Adventurers-License.txt), [Skeletons](art/kay/Skeletons-License.txt), [Character Animations](art/kay/Character_Animations-License.txt), [Fantasy Weapons Bits](art/kay/FantasyWeaponsBits-License.txt) |

[Godot Engine](https://godotengine.org/license/) uses the MIT license. Include the engine copyright and license and applicable third-party notices with distributed games. See [Godot's distribution guidance](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html).
