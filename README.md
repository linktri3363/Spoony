# Spoony

Shows which bard songs everyone has, and how long each one has left. When someone dies or gets dispelled, you can
see what's still up and what needs a re-sing.

             March  Minuet  Minuet  Madrigal
             Honor  V       IV      Blade
    Linktri  5:14   5:17    5:20    5:22
    Lacia    5:14   --      5:20    5:22
    Ripapa   KO

(Sample names and times.)

- **On BRD:** a table of your party, your alliance or everyone nearby.
- **On any other job:** just your own songs.

It switches by itself when you change jobs.

## Install

Clone this repo into `Windower/addons` so the folder is named `Spoony`, then:

    //lua load spoony

A **Songs** button joins your button row. Click it to show or hide the window. Drag the button or the window's top
bar to move them.

## On any other job

    Valor Minuet V  LOST
    Honor March     0:42
    Blade Madrigal  4:51

Your own songs, soonest to end first. Every time is exact. A song you lose early (dispelled, KO) stays up as `LOST`
for 10 seconds. The window hides when you have no songs; click the **Songs** button to bring it up for a few seconds
so you can move it.

## On BRD: who it shows

Click **Party**, **Alliance** or **All** at the top of the window. If you target someone the toggle covers, they're
also shown on their own line at the top.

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

Orange is under a minute, red is under 30 seconds.

Estimates use how long that bard's songs last on you. Until one has landed on you, Spoony assumes 4 minutes
(`//spoony guess` changes that). Troubadour doubles the estimate.

## Commands

`//spoony` or `//songs`

| Command | What it does |
|---|---|
| `//spoony` | Show or hide the window |
| `//spoony party` / `alliance` / `all` | On BRD: who to show |
| `//spoony next` | Switch to the next of those (handy for a keybind) |
| `//spoony trusts` | Show or hide trusts |
| `//spoony size <8-16>` | Text size |
| `//spoony opacity <20-100>` | Background |
| `//spoony guess <seconds>` | Assumed duration for a bard whose songs never landed on you |
| `//spoony cap <2-5>` | Songs per bard outside your party (4; Clarion Call adds one) |
| `//spoony clear` | Forget everyone the game doesn't report on |
| `//spoony button` | Put the button back in your row |
| `//spoony debug` | Print the raw song timers, for bug reports |

Spoony only reads what the game already sends. It never sends anything to the server.

## Tests

`pip install lupa`, then from this folder: `python tests/run.py tests/test_spoony.lua`

## License

MIT. By Linktri @ Asura. Uses [LinkUI](https://github.com/linktri3363/LinkUI).
