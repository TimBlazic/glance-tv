# Glance

Glance turns an Apple TV into a personal home screen. A small menu bar app on your Mac reads the things you choose and sends them to the TV.

![The home screen on the TV: a greeting, agents that need an answer, earnings, followers, the week and AI usage](docs/tv-home.jpg)

It is an early version, made for one person with one Mac and one Apple TV. All pictures here show made-up data.

## Features

### Home

One screen with everything you chose. Move with the remote and press a part to open it in full. Parts that you don't connect say "Not connected".

### Agents

See which Claude Code sessions on your Mac wait for your answer, which are working and which finished today. Open one to read its question and its last steps. You answer on the Mac, where the agent runs.

| The list | One agent |
| --- | --- |
| ![Agents that wait for an answer, with those working and finished beside them](docs/tv-agents.jpg) | ![One agent's question with its last steps](docs/tv-agent.jpg) |

### Alerts

While Glance is open, a banner and a soft sound tell you when an agent asks something or a payment comes in. It goes away by itself after a few seconds.

![A banner at the top of the home screen with an agent's question](docs/tv-alert.jpg)

### AI usage

How much of your Claude plan is used, over five hours and over the week, when it starts over, and which projects used the most. Grok Bot's weekly usage can stand next to it.

![Claude and Grok Bot usage with the projects that used the most](docs/tv-usage.jpg)

### Earnings

What you earned from Stripe in the last 7 days, 30 days or 3 months, or this year, with MRR, subscribers and the latest payments.

![Earnings of the last 30 days as a bar chart, with MRR and the latest payments](docs/tv-earnings.jpg)

### Pull requests

A button on the home screen says how many pull requests on GitHub wait for you. Open it to see why: someone wants your review, the checks failed, there are conflicts or it is ready to merge.

![Three pull requests, each with the reason it waits](docs/tv-pulls.jpg)

### X

Your followers, the new ones by day, the views on posts from the last 30 days, and your latest and best posts.

![Followers on X with new followers by day and the latest posts](docs/tv-x.jpg)

### Calendar

Your next seven days, from the calendars on your Mac. Go right to move on day by day.

![Seven days side by side with their events](docs/tv-week.jpg)

Press a day to see its events in full. Under Calendars you pick which ones to show. An event that is in two of them shows up once.

| One day | Your calendars |
| --- | --- |
| ![The events of one day in a drawer](docs/tv-day.jpg) | ![A drawer with calendars to turn on and off](docs/tv-calendars.jpg) |

### Vision board

Pictures you add on the Mac, each with a title, a note and progress if you like.

![A vision board with five goals, one of them with its MRR so far](docs/tv-vision-board.jpg)

Count the progress by hand, or link a goal to your MRR, earnings, subscribers or followers on X and it updates itself.

<img src="docs/mac-goals.jpg" alt="The vision board on the Mac with three goals and their progress" width="560">

### Weather

The temperature stands next to the time. You pick the place on the Mac.

<img src="docs/mac-weather.jpg" alt="Picking a place for the weather on the Mac" width="560">

### Backgrounds

Pick one of ten backgrounds on the TV, or send a photo of your own from the Mac.

![Ten backgrounds to choose from](docs/tv-backgrounds.jpg)

### Send to the TV

Paste a YouTube or Apple Music link in the menu bar on the Mac. Play it on the TV at once or keep it for later.

| A video | A song |
| --- | --- |
| ![A sent video with a button to watch it in YouTube](docs/tv-sent-video.jpg) | ![A sent song with a play button](docs/tv-sent-music.jpg) |

You can also send links from the share sheet of your iPhone:

1. Make a folder in iCloud Drive, for example "Send to TV". On the Mac, choose Links from iPhone in the menu of Glance and pick that folder.
2. In the Shortcuts app on the iPhone, make a shortcut that shows in the share sheet and takes URLs.
3. Add the action Text with Shortcut Input in it.
4. Add the action Save File, turn off Ask Where to Save, choose the folder and give the file a name that ends in `.txt`.

<img src="docs/mac-iphone.jpg" alt="The page on the Mac where you pick the folder for links from the iPhone" width="560">

### Show a Mac window

Pick one window on the Mac and it shows on the TV, without sound. The button is in the same menu bar panel as the links.

<img src="docs/mac-send.jpg" alt="The menu bar panel with a link to send and a button to pick a window" width="420">

### Customize Home

Choose on the Mac which parts the home screen shows, and drag them into the order you want. The small picture shows the result before it is on the TV.

<img src="docs/mac-customize-home.jpg" alt="Customize Home on the Mac with a preview and a switch for each part" width="560">

### Connect the sources

Each source has its own page on the Mac with the steps to connect it. You can start with one and add the others later. [What each source needs](#what-each-source-needs) lists them with their cost.

<img src="docs/mac-connect.jpg" alt="The list of sources on the Mac, each with a Connect button" width="560">

### Pairing

The TV shows six digits and you type them on the Mac. You do this once.

![A six-digit code on the TV](docs/tv-code.jpg)

## How it works

- The **TV app** shows the data. It keeps the last data it received, so it has something to show while your Mac is away.
- The **Mac app** reads the sources and sends the result to the TV. The Mac has to be awake for new data.

Both have to be on the same network. The TV shows a six-digit code, you type it on the Mac once, and the two agree on a key that only they have. After that they find each other over Bonjour and talk over TLS. The TV accepts connections only while its app is open. The Mac never opens a port.

## What you need

- A Mac with macOS 15 or later
- An Apple TV with tvOS 18 or later, or the simulator
- Xcode 26 or later with the tvOS platform
- An Apple developer team, to run the app on a real Apple TV

## Build

1. Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig` and fill in your team and a bundle prefix of your own. Git ignores that file.
2. Open `Glance.xcodeproj` and run the `TV` scheme on your Apple TV and the `Mac` scheme on your Mac.

The simulator doesn't need step 1. The launch argument `-demo` shows made-up data there.

To run the tests of the shared code:

```sh
cd Core && swift test
```

The `TV` scheme also has tests that go through every screen with the remote in the simulator.

## What each source needs

You connect everything in the Mac app, which explains each step.

| Source | What you do | Cost |
| --- | --- | --- |
| Claude Code | Click Connect. Glance reads the session files in `~/.claude/projects`. | Free |
| Claude limits | Run `claude auth login` once, then click Connect. Every 15 minutes Glance asks Claude Code for its own usage report. | Free, and takes nothing from your plan |
| Grok Bot | Click Connect. Glance reads the weekly usage that the Grok Bot app saves on your Mac, and none of your chats. | Free |
| GitHub | Install the [GitHub CLI](https://cli.github.com) and run `gh auth login` once, then click Connect. Every 5 minutes Glance asks it for your open pull requests. | Free |
| Weather | Search for a town and pick it. The temperature comes from [Open-Meteo](https://open-meteo.com). | Free for non-commercial use |
| Stripe | Paste a restricted key that can only read balance transaction sources, subscriptions and coupons. | Free |
| Calendar | Allow access to your calendars and pick the ones to show. Google calendars work if you added the account to macOS. | Free |
| X | Paste your username and the Bearer Token of your own developer app. | You pay X for each read. Glance reads once a day, counts the cost itself and never spends more than $2 a month. |

## Privacy

There is no server and no analytics.

- Your keys stay in the Keychain of your Mac. The TV never gets them.
- Glance doesn't read your Claude sign-in. It asks Claude Code, which uses its own. It asks the GitHub CLI for pull requests in the same way.
- The TV gets what it shows, including agents' questions, event names, post texts and titles of pull requests, over the encrypted connection. It keeps the last copy on the device.
- The Mac app connects to Stripe and X if you set them up, and to YouTube or Apple for the title and picture of a link you send. Claude Code contacts Anthropic for the usage report, and the GitHub CLI contacts GitHub.
- Open-Meteo gets the name you search for and the place you pick, rounded to about a kilometre.
- A shared window is not recorded, and you pick it again each time.

## Known limits

- It works with one Mac and one Apple TV.
- Only Claude Code sessions on the same Mac show up. Claude Code has no supported way for another app to read the ones that run on the web.
- Grok Bot's usage is as new as the last time the Grok Bot app read it, and Glance shows that time. The file has no public format, so an update of Grok Bot can stop it from working.
- YouTube links open in the YouTube app on the Apple TV, which has to be installed. Apple Music needs a subscription, and MusicKit turned on for your app identifier in your developer account.
- Claude sometimes refuses to give the usage numbers for a while. Glance then shows the last ones with their time.
- The apps are in English only.

## Code

- `Core`: the data model, pairing, the connection and the readers for each source, with tests
- `TV`: the Apple TV app
- `Mac`: the menu bar app
- `Shared`: colours, fonts and number formats for both apps
- `RemoteTests`: tests that use the TV app with the remote

## Licence and credits

The code is under the MIT licence. The font Red Hat Display is under the SIL Open Font License, in `Shared/RedHatDisplay/OFL.txt`. The backgrounds were made for Glance from pictures of works in The Metropolitan Museum of Art, which are CC0. `CREDITS.md` lists each work. Weather data by [Open-Meteo.com](https://open-meteo.com), under CC BY 4.0.

Glance is not affiliated with Apple, Anthropic, Stripe, X, GitHub, Open-Meteo or YouTube.
