# MacAnimations 2027

Animations for your Mac, drawn live with Metal, with original synthesized sound.

![Boot animation, wallpaper and Goodnight](docs/overview.jpg)

| Part | What it does |
|---|---|
| **Boot animation** | Plays once after each real restart, right after you log in, and welcomes you by name |
| **Live wallpapers** | Six moving scenes that react to your cursor, chosen in the Wallpapers app |
| **Charger animation** | A magic circle fills to your battery percentage when you plug in |
| **Goodnight** | Shut Down, Restart or Hibernate, with the boot animation in reverse |

![The six wallpapers](docs/wallpapers.jpg)

## Install

The quickest way is the command at <https://macanimations-2027.vercel.app>. To build it yourself:

You need macOS 15 or later, on Apple silicon or Intel, and Apple's command line tools (`xcode-select --install`).

Download or clone this repository, then run this in its folder:

```
./build.sh
./install.sh
```

To install only some parts: `./install.sh boot`, `./install.sh wallpaper` or `./install.sh goodnight`. The boot animation plays once when you install it.

Everything goes in your own user folder. It needs no admin password and changes no system files or security settings. Remove it all with `./uninstall.sh`.

## Use your own name

MacAnimations 2027 uses your first name and your Mac's model. To change them:

```
defaults write local.macanimations name "Sam"
defaults write local.macanimations macName "Spaceship"
```

## Good to know

- The boot animation plays **after** you log in. macOS doesn't let apps run before that.
- Press any key to skip the boot animation, or to cancel Goodnight.
- **Hibernate is normal macOS sleep** with a different name, so save your work first.
- The first time you use Goodnight, macOS asks to let it control System Events. That is how it shuts down, restarts or sleeps your Mac.
- The wallpaper keeps moving on battery, which uses some power. Hide it from the moon icon in the menu bar.

## Status

Developed on an Intel MacBook Pro. It also builds for Apple silicon, but hasn't been tested on a real Apple silicon Mac yet. Reports are welcome.

To try Goodnight without affecting your Mac:

```
build/Goodnight.app/Contents/MacOS/Goodnight --dry-run --choose shutdown
```

## License

MIT. See [LICENSE](LICENSE).
