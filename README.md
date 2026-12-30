> [!CAUTION]
> # 🛑 DO NOT CONTACT ME IN GAME ABOUT THIRD-PARTY CONTENT OR ADD-ONS 🛑
> **This means no tells, no party chat, no linkshell chat. Do not bring it up in game at all.**

# Spoony

Shows which bard songs everyone has, and how long each one has left. When someone dies or gets dispelled, you can
see what's still up and what needs a re-sing.

    Songs    March  Madrigal  Minuet  Minuet
             Honor  Blade     V       IV
    Linktri  5:14   5:22      5:17    5:20
    Lacia    5:14   5:22      --      5:20
    Ripapa   KO

(Sample names and times.)

- **On BRD:** a table of your party, your alliance or everyone nearby.
- **On any other job:** just your own songs.

It switches by itself when you change jobs.

## Install

Clone this repo into `Windower/addons` so the folder is named `Spoony`, then:

    //lua load spoony

The display is plain text on screen in [EnemyBar2](https://github.com/linktri3363/EnemyBar2)'s look. Drag it by its
text to move it. It hides when there are no songs to show.

## The Songs button

A **Songs** button joins your button row (Hub, EB2 and so on).

- **Click:** opens the settings window. While it's open, a sample shows if nobody has songs, so you can place the display.
- **Right-click:** switches between Party, Alliance and All players (on BRD).
- Can't find it? Type `//spoony button`.

## On any other job

    Valor Minuet V  LOST
    Honor March     0:42
    Blade Madrigal  4:51

Your own songs, soonest to end first. Every time is exact. A song you lose early (dispelled, KO) stays up as `LOST`
for 10 seconds. It has its own spot on screen, separate from the BRD display.

## On BRD: who it shows

Choose Party, Alliance or All players in the settings, or right-click the Songs button. If you target someone that
covers, they're also shown on their own line at the top (you can turn that off).

| Who | Which songs | Time left |
|---|---|---|
| You | Exact, from the game | Exact |
| Your party | Which types: exact, from the game. Which Minuet or March: from seeing it sung | Exact if the same cast also hit you, otherwise an estimate |
| Trusts, alliance, other players | Worked out from what happens near you | Estimate |

The game sends no buff list for trusts, the alliance or other players. For them, anything that happened out of range,
or before you loaded Spoony, won't show, and a song can stay up after it was really lost.

## Reading the times

| You see | It means |
|---|---|
| `4:51` | Exact time left |
| `~4:51` | Estimate |
| `4:51?` | They lost one of the songs marked `?`. The game only says "a Minuet", not which one |
| `?` | They have it, but the time isn't known |
| `?` under a song's name | They have it, but it was sung before Spoony was watching |
| `--` | Missing: someone else in that party has it |

Times use your PC's clock. If they're all off by the same amount, sync your clock in Windows settings.

White is exact and blue is an estimate. Orange is under a minute, red is under 30 seconds.

Buff timers stand still during loading screens. Yours are corrected right away. Your party's are moved by the same
amount and shown as estimates (`~`) until the next song, since everyone loads at a different speed.

Estimates use how long that bard's songs last on you. Until one has landed on you, Spoony assumes 4 minutes
(`//spoony guess` changes that). Troubadour doubles the estimate.

## Commands

`//spoony` or `//songs`

| Command | What it does |
|---|---|
| `//spoony` | Open the settings window |
| `//spoony show` / `hide` | The display |
| `//spoony party` / `alliance` / `all` | On BRD: who to show |
| `//spoony next` | Switch to the next of those (handy for a keybind) |
| `//spoony trusts` | Show or hide trusts |
| `//spoony size <6-20>` | Text size |
| `//spoony font <name>` | Font |
| `//spoony guess <seconds>` | Assumed duration for a bard whose songs never landed on you |
| `//spoony cap <2-5>` | Songs per bard outside your party (4; Clarion Call adds one) |
| `//spoony clear` | Forget everyone the game doesn't report on |
| `//spoony button` | Bring the Songs button back to your row |
| `//spoony debug` | Print the raw song timers, for bug reports |

Spoony only reads what the game already sends. It never sends anything to the server.

## Tests

`pip install lupa`, then from this folder: `python tests/run.py tests/test_spoony.lua`

## License

MIT. By Linktri @ Asura. Uses [LinkUI](https://github.com/linktri3363/LinkUI).
