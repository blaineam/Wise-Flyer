<p align="center">
  <a href="https://wemiller.com/apps/wise-flyer/"><img src="docs/readme/icon.png" width="128" height="128" alt="Wise Flyer's app icon"></a>
</p>

<h1 align="center">Wise Flyer</h1>

<p align="center"><b>One tap. One owl. One more try.</b></p>

<p align="center">
  <a href="https://apps.apple.com/app/id853900499"><img src="docs/readme/app-store.png" height="44" alt="Get Wise Flyer on the App Store"></a>&nbsp;
  <a href="https://wemiller.com/apps/wise-flyer/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="Four Wise Flyer screens: getting ready, flying between pipes, the ATTACK match list, and the score card">
</p>

Tap to keep a barn owl in the air. Slip between the pipes. Mind the bony hands reaching out of them. You'll crash, you'll say "one more", and it will be half past eleven.

## What's in the nest

- **A game you learn in one second.** Each tap lifts the owl, and gravity does the rest.
- **Medals worth staying up for.** Bronze at 5, silver at 15, gold at 30 and platinum at 50.
- **ATTACK.** Take turns with a friend over Game Center or iMessage. Miss their score and you earn a letter. Spell ATTACK and you lose.
- **Races by link.** Share a link or a QR code, and friends join from another iPhone or any web browser. Everyone flies the same pipes at the same time.
- **Peace and quiet.** No ads, and it plays offline. Only races, matches and the leaderboard need a connection.

## Get it

[Wise Flyer is on the App Store](https://apps.apple.com/app/id853900499) for iPhone and iPad, with iOS or iPadOS 26 or later. You buy it once, and everything is included.

## Build it yourself

You need a Mac with a current version of Xcode. Races use a second open-source project, [Tether](https://github.com/blaineam/Tether), which has to sit two folders up:

```sh
mkdir -p nest/games && cd nest
git clone https://github.com/blaineam/Tether.git
git clone https://github.com/blaineam/Wise-Flyer.git games/Wise-Flyer
open games/Wise-Flyer/WiseFlyer.xcodeproj
```

Choose your own team under Signing, then press Run.

Want to know how an iPhone and a web browser agree on every single pipe? [How races work](docs/cross-play.md) has the answer.

## Lend a wing

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/Wise-Flyer/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## Where the owl came from

Wise Flyer grew out of [SprityBirdInSwift](https://github.com/fsiu/SprityBirdInSwift) by [Frederick Siu](https://github.com/fsiu), a Swift port of [SprityBird](https://github.com/kirualex/SprityBird) by [Alexis Creuzot](https://github.com/kirualex). Thank you both.

## License

Wise Flyer's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with Wise Flyer, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Parts made by other people keep [their own licenses](THIRD-PARTY-NOTICES.md).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
