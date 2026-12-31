# TSB Fishing Macro

> [!IMPORTANT]
> **Please read this whole page before you download or message me.** Most questions are answered here.

A free fishing macro for **The Strongest Battlegrounds** (Roblox, Windows only). Made by Azurith.

It reads your screen, casts, clicks when a fish bites, plays the reel minigame and casts again.

## Download

| | Needs AutoHotkey 2 | Can edit the fishing settings |
|---|---|---|
| [**EXE version**](https://github.com/AzurithFalls/The-Strongest-battlegrounds-Fishing-Macro/raw/HEAD/TSB-fishing-macro-exe.zip) (still 2.8, the 2.9 exe comes later) | No | No |
| [**Script version**](https://github.com/AzurithFalls/The-Strongest-battlegrounds-Fishing-Macro/releases/latest/download/TSB-fishing-macro-script.zip) | [Yes](https://www.autohotkey.com) | Yes |

Extract the zip first, then follow `READ ME FIRST.txt` inside it.

Windows may warn about an unknown app, because the exe isn't signed. If you'd rather not run an exe, use the script version: you can read all of its code in [`tsb-fishing.ahk`](tsb-fishing.ahk).

## How to use

1. Join a server. You can stand anywhere on the map: the macro walks to the lake by itself.
2. Press **F6** to start or pause. **F7** quits.
3. Keep Roblox as the active window. The macro uses your mouse and keyboard while it fishes.

## Installing AutoHotkey (script version only)

The EXE version doesn't need this.

1. Go to [autohotkey.com](https://www.autohotkey.com) and click **Download**.
2. Choose **v2.0**. Version 1.1 will not work.
3. Open the downloaded file and click **Install**.
4. Double-click `tsb-fishing.ahk` to open the macro.

## Discord messages (optional)

Open the **Discord** page in the macro window and fill in these two.

**Webhook link** (where the reports are sent). You need your own server, or permission to manage webhooks in one.

1. On a computer, hover over the channel and click the gear (**Edit Channel**).
2. Go to **Integrations > Webhooks > New Webhook**.
3. Click the new webhook, then **Copy Webhook URL**, and paste it into the macro.

Keep this link private: anyone who has it can post in your channel.

**User ID** (who gets pinged)

1. In Discord, open **User Settings > Advanced** and turn on **Developer Mode**.
2. Right-click your own name and click **Copy User ID**, then paste it into the macro.

Press **Save and send test** to check that it works.

## What it does

- Casts, reels and recasts by itself
- Walks to the lake, and back again when someone knocks you away
- Can change the server when you get attacked or after a number of minutes. It picks a public server with few players, or your own private server
- Can join again when Roblox closes or crashes
- Opens the present when a white fish is caught. If it holds a free limited emote, it takes the one you chose on the Preferences page. If you chose none, or that one can't be taken, it waits for you to pick, and it can ping you on Discord
- Shows fish landed, fish per hour and gingerbread per hour
- Optional Discord reports, and a ping when nothing has been caught for a while
- Tells you when there is a new version, and updates with one click. The old version goes to the Recycle Bin, or stays if you turn that off on the **Tuning** page
- Lets you turn these on or off on the **Preferences** page. Changing the server and joining again are off until you turn them on
- Has a log you can copy when you need help

## Requirements

- A Windows PC with the normal Roblox desktop app
- Default controls: WASD to walk, Space to jump, Q to dash, E to fish, I and O to zoom
- Sleep mode off for long runs
- Made on a 1920x1080 screen. Other sizes should work but have not been tested
- Night light, HDR and other colour filters may confuse it

## Known limits

- The walk back doesn't always work. It can take a while when other players keep attacking, or when something big is in the way.

Sorry in advance for any bugs or problems. I don't have any testers right now, but I might add some soon. Until then, your reports are the best way to get things fixed.

## Help

Press **Issues** in the bottom right corner of the macro window. It shows who to message and copies the log for you.

## Credits

Lake detection, and the server hop when you get hit, inspired by Ananas.

## License

You may use, change and share this macro for free, as long as you don't make money from it, keep "Made by Azurith" visible in the window, say what you changed and include the license. The full terms are in [LICENSE.txt](LICENSE.txt). The exe contains AutoHotkey, which has [its own license](AutoHotkey%20license.txt).

Macros can be against the rules of Roblox or the game. Use it at your own risk.
