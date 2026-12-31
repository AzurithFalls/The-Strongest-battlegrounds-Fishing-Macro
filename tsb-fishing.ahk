#Requires AutoHotkey v2.0
#SingleInstance Force
; ============================================================
;  TSB fishing macro
;  Copyright (c) 2026 Azurith
;  You may change and share this for free, but not make money from it.
;  Keep "Made by Azurith" visible in the window and include LICENSE.txt,
;  which has the full terms.
;
;  F6 = start / pause      F7 = quit
;  Stand where the "E - Fish" prompt shows, then press F6.
;  It sets the camera zoom itself (holds I, then O for a moment).
;
;  Discord settings are saved in %AppData%\TSB fishing macro, not next to
;  this file, so sharing the macro does not share your webhook.
; ============================================================

; ---------- fishing settings ----------
ZOOM_IN_MS  := 2000    ; on start: hold I this long to zoom in...
ZOOM_OUT_MS := 100     ; ...then hold O this long
HOLD_E_MS   := 1500    ; how long E is held to cast
BITE_WAIT   := 20000   ; no "!" for this long -> cast again (2583 bites: none took longer than 12.3 s)
AFTER_REEL  := 1200    ; wait after a reel ends before looking for the prompt
STEP_MS     := 60      ; length of one small walking step
MAX_AWAY    := 3.4     ; prompt further away than this many steps: step towards it
BLIND_WAIT  := 15000   ; prompt hidden: how long to stand still and watch for a bite
MAX_SWEEPS  := 3       ; searches for a lost prompt before it stops walking and pings you
MIN_RED     := 25      ; red samples needed to count as "!" (at 1080p)
AUTO_WALK   := true    ; walk back to the lake when knocked away (false = ping you instead)
HIT_VIEW    := 0.6     ; this much of the view changed since the cast = knocked away
LAYER_HIDDEN := 0x11    ; the path on screen: kept out of all screen captures
WALK_MAX_MS := 150000   ; give up walking back after this long
TURNS_ALL   := 5       ; how many looks make a full turn when it searches the lake
LOOK_DOWN   := 45      ; camera angle while walking (80 = straight down)
LOOK_FAR    := 30      ; the same when the lake is too far off to see like that
TURN_SPEED  := 127.7     ; degrees per second the arrow keys turn the camera
WALK_SPEED  := 0.18    ; how far the character runs in a second (1 = the distance of the camera)
GATE_KEEP   := 0.6     ; never walk closer to the race gate than this (same measure)
MAP_LAKE   := [0, 1.6]          ; the lake's middle on the map; the race gate is 0,0
MAP_TREE   := [-3.09, 1.15]     ; the big tree
MAP_DUMMY   := [-1.2, 2.45]  ; the training dummy in the square
STRONG_FISH := 14      ; this many strongly coloured spots on the bar are a fish, whatever pale things are there
LOOKAHEAD   := 0.28    ; seconds of prediction while reeling (raise if it overshoots)
; Search areas, as fractions of the Roblox window
BITE_BOX := {x1: 0.44, y1: 0.30, x2: 0.56, y2: 0.56}
BAR_BOX  := {x1: 0.12, y1: 0.18, x2: 0.56, y2: 0.94}
GOLD_BOX := {x1: 0.86, y1: 0.905, x2: 0.947, y2: 0.965}   ; gingerbread number
; --------------------------------------

VERSION := "2.9.1"
UPDATE_URL := "https://github.com/AzurithFalls/The-Strongest-battlegrounds-Fishing-Macro/releases/latest/download/"      ; the files attached to the latest release (version.txt and the macro), ending in /  (empty = no update check)
CREDIT := "Made by Azurith"  ; the license requires this to stay visible in the window
HELP_NAME := "azuriththefallen_."      ; who to DM about issues (shown on the Issues page)
WIN := "ahk_exe RobloxPlayerBeta.exe"
PLACE_ID := 10449761463        ; The Strongest Battlegrounds
LOGFILE := A_ScriptDir "\tsb-fishing.log"
DATADIR := EnvGet("TSB_DATA") || A_AppData "\TSB fishing macro"
INI := DATADIR "\settings.ini"
CoordMode "Mouse", "Client"
SendMode "Event"
SetKeyDelay 30, 50
DllCall("winmm\timeBeginPeriod", "uint", 1)

running := false, state := "cast", stateUntil := 0, reeling := false, bitten := false
stepPx := 0.10, sweeps := 0, everSeen := false, presentUntil := 0
hooked := 0, landed := 0, lost := 0, held := false, hits := 0, hopping := false, wasOut := false, lastHit := -99999
zoomExtra := 0, zoomFits := false, dry := 0      ; how much further out than normal, whether a fish was caught like that, casts without a bite in a row
auraMode := false, falseBites := 0, noBites := 0, lineOut := true   ; lineOut = can the line be out? Not known at the start
castAt := 0, serverAt := 0, nextLook := 0, still := 0
activeMs := 0, runFrom := 0, lastCatch := 0, quietFrom := 0, nextReport := 0
gold := "", goldTry := "", goldTries := 0, earned := 0
status := "Paused", logLines := [], hooks := [], upd := {req: 0, until: 0, ver: "", sum: ""}
heading := 0, posX := 0, posY := 0, gateAt := 0, trackAt := 0
tracing := false, tiltPx := 0, turnPx := 0, north := "", place := 0, sights := [], treeAt := 0, seekDist := 0, castPrint := 0, shifts := 0, shiftLook := 0, knocked := false, lakeNear := false, thrown := false, forgot := false, hp := "", hurtAt := 0, diedAt := 0, lakeAt := 0, atLake := 0, walkedBack := false, layer := 0, aimAt := 0, trail := [], lakeSeen := 0, lakeDist := 9, sceneLight := 0, treeDone := false, blindMs := 1500, lookDown := 45, roams := 0, views := []
for a in A_Args
    if a = "trace"
        tracing := true
try FileMove LOGFILE, A_ScriptDir "\tsb-fishing.previous.log", true

cfg := LoadSettings()
AUTO_WALK := cfg.autoWalk
OnError HandleError
OnExit HandleExit
BuildUi()
Log_("TSB fishing macro " VERSION " ready")
SetTimer Tick, 10
SetTimer CheckUpdate, -2000
SetTimer DropOld, -5000
SetTimer(() => SetTimer(CheckUpdate, 21600000), -2100)
SetTimer Refresh, 500
SetTimer Watchdog, 5000
SetTimer PollHooks, 200
SetTimer IdleGold, 4000
SetTimer WatchHits, 60
Hud_("Paused. F6 start, F7 quit")

F6::Toggle()
F7:: {
    Log_("F7 pressed")
    ExitApp
}
for a in A_Args
    if a = "start"
        Toggle()

Toggle() => running ? StopRun("Paused") : StartRun()

StartRun() {
    global running, runFrom, quietFrom, nextReport
    if !WinExist(WIN) {
        Hud_("Roblox isn't open")
        Log_("can't start: Roblox isn't open")
        return
    }
    WinActivate WIN
    SetState("zoom", 400)
    Log_("started")
    runFrom := quietFrom := A_TickCount
    global hp := "", hurtAt := 0, diedAt := 0, walkedBack := false
    nextReport := A_TickCount + cfg.reportMin * 60000
    CountHit("reset", 0)
    global hits := 0, wasOut := false, serverAt := A_TickCount
    global sweeps := 0, everSeen := false, stepPx := 0.10
    running := true
    if cfg.startStop
        Notify("Fishing started", 0x3BA55D)
}
StopRun(why, ping := false) {
    global running, activeMs
    if !running
        return
    running := false
    activeMs += A_TickCount - runFrom
    ReleaseAll()
    Hud_(why ". F6 start, F7 quit")
    Log_("stopped: " why)
    if cfg.startStop || ping
        Notify("Fishing stopped: " why, 0x99AAB5, ping)
}

Tick() {
    global lineOut, walkedBack, hooked, castAt, nextLook, still, reeling
    if !running
        return
    if !WinActive(WIN) {        ; never click or type into another app
        static goneAt := 0
        if WinExist(WIN)
            goneAt := 0
        else if !goneAt
            goneAt := A_TickCount
        Hud_(WinExist(WIN) ? "Waiting: click back into Roblox" : "Waiting: Roblox is closed")
        if goneAt && cfg.rejoin && AUTO_WALK && A_TickCount - goneAt > 15000
            goneAt := 0, ServerHop("Roblox closed")
        return
    }
    goneAt := 0
    ClearView()
    if HopDue() || state = "cast" && TimeUp() {      ; the time only counts between two fish
        ServerHop()
        return
    }
    if state != "wait" && A_TickCount < stateUntil
        return
    if state = "zoom" {
        Hud_("Setting zoom...")
        CloseWheel()
        if walkedBack                   ; the wheel does the same in a fifth of the time
            ZoomIn(), walkedBack := false
        else {
            Send "{i down}"
            Sleep ZOOM_IN_MS
            Send "{i up}"
        }
        if !running
            return
        Sleep 150
        Send "{o down}"
        Sleep cfg.zoomOut + zoomExtra * 50 - 30   ; the key delay is the other 30
        Send "{o up}"
        Sleep 250
        if AUTO_WALK && !tiltPx                 ; check the camera now, not after a hit
            TiltView(LOOK_FAR), DragView(-60, 0)
        Log_("zoom set" " (O for " cfg.zoomOut + zoomExtra * 50 " ms)")
        SetState("cast", 600)
    } else if state = "cast" {
        if !StartCast()
            return
        Log_("cast")
        castAt := nextLook := A_TickCount, still := 0
        global castPrint := 0, shifts := 0, knocked
        SetState("wait", cfg.biteWait)
        if !bitten
            UpdateGold()        ; a bite takes seconds, so there is time to read it now
    } else {
        Hud_("Waiting for bite...")
        red := RedMark()
        if red && CloseWheel()
            return
        if red {
            WinGetClientPos , , &w, &h, WIN
            Click w * 0.5, h * 0.66
            fish0 := landed + lost, got := landed
            reeling := true     ; keeps the window's timers out of the way
            hooked += 1
            Log_("bite " hooked " red=" red " -> clicked")
            Hud_("Reeling...")
            try
                Reel()
            finally
                reeling := false, lineOut := false
            CheckBite(landed + lost > fish0)
            if landed = got && AUTO_WALK && CanWalk() {     ; something behind may push the camera in, so the bar is off the screen
                Log_("missed that one, looking from another side")
                Turn(70), castPrint := 0        ; the new view is not a knock
            }
            SetState("cast", cfg.rest)
        } else if (hit := AUTO_WALK && everSeen && Hurt()) || MovedAway() {
            Log_(hit ? "hit while fishing" : "the view jumped: knocked away")
            knocked := true
            SetState("cast", 0)
        } else if A_TickCount > stateUntil {
            Log_("no bite, recasting")
            NoBite()
            SetState("zoom", 0)       ; the zoom may have been off, with the character in front of the mark
        } else if A_TickCount - castAt > 2000 && A_TickCount > nextLook {
            ; the prompt is hidden while the line is out: seeing it means the cast failed
            nextLook := A_TickCount + 700
            still := FindPrompt() ? still + 1 : 0
            if still >= 2 {
                Log_("cast didn't take, recasting")
                SetState("cast", 0)
            }
        }
    }
}

; Casts. The prompt is fixed to the lake, so its place on screen tells how far the
; character has drifted: StepCloser() makes up for it before a cast.
; If the prompt can't be seen, something may just be covering it (a health bar, say).
; Then it holds E anyway and stands still, watching for the "!". Only when that brings
; nothing does it search around, always ending where it began, so it can't wander off.
StartCast() {
    global bitten := false, sweeps, everSeen, knocked
    static failed := 0, rezoomed := false
    OpenPresent()
    if !running || !WinActive(WIN)
        return false
    Hud_("Casting...")
    if diedAt {
        knocked := false
        return GoBack()
    }
    if knocked {                        ; straight back, unless it landed at a prompt
        knocked := false, end := A_TickCount + 800
        while !(p := FindPrompt()) && A_TickCount < end
            Sleep 60
        if p {                          ; or was it only flying past one?
            Sleep 300
            p := FindPrompt()
        }
        if !p
            return GoBack(true, true)
    }
    p := WaitPrompt(2000)
    if HopDue()
        return false
    ; Just started and no prompt: it isn't at the lake, so it walks there. Only with the lake all around
    ; it may be there after all, with something in front of the prompt or the line already out.
    if !p && !bitten && AUTO_WALK && !everSeen && sweeps < MAX_SWEEPS && running && WinActive(WIN) {
        if (k := FindLake(true).score) < 60 {
            Log_("no Fish prompt here (lake " Round(k) "): walking to the lake")
            return GoBack()
        }
        Log_("no Fish prompt, but the lake is right here (" Round(k) ")")
    }
    if !p && !bitten && everSeen {      ; the reel pushes you back a bit: try one step
        Step("w")
        p := WaitPrompt(500)
        if !p && !bitten
            Step("s")
    }
    ; hit during the reel. A big lake around it means the reel only pushed it a bit
    if !p && !bitten && AUTO_WALK && everSeen && castPrint && ViewDiff(castPrint, ViewPrint()) > HIT_VIEW
        && FindLake(true).score < 60 {
        Log_("somewhere else than at the last cast: knocked away")
        return GoBack(true, true)
    }
    if !p && !bitten && running && WinActive(WIN) && LeaveRace()
        return false
    if p && AUTO_WALK && !IsFishPrompt(p, 12)       ; a snow pile: E would pick up a snowball
        return GoBack()
    if p {
        everSeen := true, sweeps := 0, rezoomed := false
        if StepCloser(p) && HoldE() {
            failed := 0
            return true
        }
        if HopDue()
            return false
        if !bitten {
            Log_("cast didn't start, trying again")
            if Mod(++failed, 3) = 0
                DropBall()
            return false
        }
    }
    if bitten
        return LineWasOut()
    if AUTO_WALK && everSeen && FindLake(true).score < 12 {     ; hardly any lake around: knocked away
        Log_("not at the lake any more")
        return GoBack()
    }
    UpdateGold()
    if sweeps < MAX_SWEEPS {
        Log_("prompt not visible, held E anyway, watching for a bite")
        HoldE()
    }
    if Watch(BLIND_WAIT)
        return bitten ? LineWasOut() : false
    if !running || !WinActive(WIN) || sweeps >= MAX_SWEEPS
        return false
    if AUTO_WALK && !everSeen
        return GoBack()
    if !rezoomed {                      ; too close, the character hides the prompt as well: before walking around, set the camera again
        rezoomed := true, NoBite(), SetState("zoom", 0)
        return false
    }
    Log_("no bite, looking for the prompt nearby")
    for key in ["w", "w", "s", "s", "s", "s", "w", "w"] {
        if !running || !WinActive(WIN)
            return false
        Hud_("Looking for the fishing spot...")
        Step(key)
        if WaitPrompt(500) {
            Log_("prompt found again")
            return false                ; the next try casts
        }
        if bitten
            return LineWasOut()
    }
    if AUTO_WALK && everSeen && GoBack(false)      ; too far out on the water, say: back onto the ice
        return false
    if ++sweeps >= MAX_SWEEPS {
        Log_("fishing spot lost: not walking any more, waiting for the prompt")
        Notify("Lost the fishing spot, please walk back to the lake", 0xED4245, true)
    }
    return false
}
; Knocked away while the line is out? The camera follows the character, so the whole view changes.
MovedAway() {
    global castPrint, shifts, shiftLook
    static sure := false                ; has the picture matched since? A flash can spoil it
    if !AUTO_WALK || !everSeen || A_TickCount - castAt < 700 || A_TickCount < shiftLook
        return false
    shiftLook := A_TickCount + 350
    if !castPrint {
        castPrint := ViewPrint(), sure := false
        return false
    }
    d := ViewDiff(castPrint, ViewPrint())
    if tracing
        Log_("  view: " Round(d, 2))
    if d <= HIT_VIEW
        sure := true
    shifts := d > HIT_VIEW ? shifts + 1 : 0
    if shifts >= 2 && !sure
        castPrint := 0, shifts := 0     ; take a new one
    if shifts < 2
        return false
    ; Players walking past and their glowing moves change the picture as well. Knocked away means
    ; it just cost health, or the lake is gone.
    if A_TickCount - lastHit > 10000 && (k := FindLake(true).score) >= 12 {
        Log_("the picture changed, but the lake is still here (" Round(k) "): fishing on")
        castPrint := 0, shifts := 0
        return false
    }
    return true
}
; With a snowball in the hands the game won't cast. A click throws it.
DropBall() {
    CloseWheel()
    WinGetClientPos , , &w, &h, WIN
    Log_("throwing away what it is holding")
    MouseMove Round(w * 0.3), Round(h * 0.7), 0
    Sleep 60
    Click
    Sleep 1200
}
; Walks back to the lake and sets the camera for fishing again. The next try then casts.
; near = it was fishing a moment ago, so the lake can't be far.
GoBack(quiet := true, near := false) {
    global sweeps, walkedBack, everSeen, castPrint := 0, lakeNear := near, lineOut := false
    if WalkToLake() {
        sweeps := 0, everSeen := true
        StandOnIce(8000)            ; the prompt also shows a bit before the ice, but then it comes and goes
        if HopDue() {               ; leaving anyway: no need to stand right
            StopTrack()
            return false
        }
        k := FindLake(true)
        Turn(GroundSpot(k.x, k.y).deg)
        loop 6 {                    ; too far out on the water: back until the prompt shows
            if WaitPrompt(500) || bitten || !running || !WinActive(WIN) || HopDue()
                break
            Step("s")
        }
        OffShore()
        StopTrack()
        walkedBack := true
        SetState("zoom", 100)
        return !quiet
    }
    StopTrack()
    if quiet && running && !HopDue() && ++sweeps >= MAX_SWEEPS
        Notify("Couldn't walk back to the lake, please help", 0xED4245, true)
    return false
}
; A few steps out onto the lake, as far as the prompt still shows. Things on the shore, like the
; candy cane, push the camera around so that the reel bar isn't in view.
OffShore() {
    loop 2 {
        if !running || !WinActive(WIN) || HopDue() || !FindPrompt()
            return
        Step("w")
        end := A_TickCount + 600
        while !(p := FindPrompt()) && A_TickCount < end
            Sleep 60
        if !p || !IsFishPrompt(p) {
            Step("s")
            return
        }
    }
}
; Stands still until a bite, the prompt, or the time is up. True for the first two.
Watch(ms) {
    end := A_TickCount + ms
    while running && WinActive(WIN) && A_TickCount < end {
        Hud_(sweeps >= MAX_SWEEPS ? "Lost the fishing spot: walk back to the lake" : "Can't see the prompt: watching for a bite")
        if WaitPrompt(1000) || bitten
            return true
    }
    return false
}
Step(key) {
    Send "{" key " down}"
    Sleep STEP_MS
    Send "{" key " up}"
    Sleep 350
}
; If the prompt is getting far away, steps towards it. Never away from it: the prompt
; only shows near an edge of the ice or shore, and you can walk out onto the water.
; Distance is in steps, so it works at any zoom. No sideways steps: the lake has several
; prompt spots, and those can switch to another one.
; Returns the prompt's place, or false if it is lost.
StepCloser(p) {
    global stepPx
    WinGetClientPos , , &w, &h, WIN
    trail := p.x "," p.y
    loop 2 {
        ahead := (h * 0.5 - p.y) / (stepPx * h)
        if Abs(ahead) <= MAX_AWAY
            break
        key := ahead > 0 ? "w" : "s"
        Step(key)
        q := WaitPrompt(1500)           ; it can blink off for a moment
        if !q {
            if !bitten {
                Step(key = "w" ? "s" : "w")     ; undo
                q := WaitPrompt(1500)
            }
            Log_("stepping closer: " trail " " key " lost, " (q ? "back at " q.x "," q.y : "still lost"))
            return q
        }
        trail .= " " key " " q.x "," q.y
        shift := Abs(q.y - p.y) / h, p := q
        if shift < 0.02 || shift > 0.22
            break                       ; the step did nothing, or another spot took over
        stepPx := (stepPx + shift) / 2  ; learn how far one step looks at this zoom
    }
    if InStr(trail, " ")
        Log_("stepped closer: " trail)
    return p
}
LineWasOut() {
    Log_("bite seen, so the line was out")
    return true
}
; Not in the normal wait: here it isn't sure that the line is out. The character's red glow has as much
; red as a far off mark, so only a solid mark counts, and none at all when the line can't be out.
Bite() {
    global bitten
    if !bitten && lineOut && SolidRed()
        bitten := true
    return bitten
}
; Holds E to cast. True if the prompt is gone afterwards. Stops early on a bite.
HoldE() {
    global lineOut
    Send "{e down}"
    end := A_TickCount + cfg.holdE
    while running && A_TickCount < end && !Bite() && !HopDue()
        Sleep 40
    Send "{e up}"
    if bitten || HopDue()
        return false
    Sleep 300
    lineOut := !FindPrompt()
    return running && lineOut
}
; The prompt's place on screen, or false if it doesn't show up in time (or on a bite).
WaitPrompt(ms) {
    end := A_TickCount + ms
    loop {
        if Bite()
            return false
        if p := FindPrompt()
            return p
        if !running || HopDue() || A_TickCount >= end
            return false
        Sleep 60
    }
}

; Looks for the prompt's key icon: a grey disc (48 px) holding a white key
; outline (27 px), on a near-black panel. Roblox draws it at a fixed size.
FindPrompt(mid := false) {          ; mid = only around the character, where it is while walking
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w * (mid ? 0.35 : 0.12)), y0 := Round(h * (mid ? 0.35 : 0.075))
    s := Snap(x0, y0, Round(w * (mid ? 0.3 : 0.76)), Round(h * (mid ? 0.35 : 0.78)))
    found := false, y := 32
    while y < s.h - 60 && !found {
        x := 32
        while x < s.w - 60 {
            if IsDisc(NumGet(s.bits + (y * s.w + x) * 4, "uint")) && (q := IsKeyIcon(s, x, y)) {
                found := {x: q.x + x0, y: q.y + y0}
                break
            }
            x += 7
        }
        y += 7
    }
    Free(s)
    return found
}
PixAt(s, x, y) => x < 0 || y < 0 || x >= s.w || y >= s.h ? 0xFF00FF : NumGet(s.bits + (y * s.w + x) * 4, "uint")
IsDisc(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    return r > 82 && r < 118 && Abs(r - g) < 5 && Abs(b - r) < 9
}
IsWhite(c) => ((c >> 16) & 0xFF) > 205 && ((c >> 8) & 0xFF) > 205 && (c & 0xFF) > 205
IsPanel(c) => Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) < 68

; (x, y) is somewhere on a grey disc: find its middle, then check the outline.
IsKeyIcon(s, x, y) {
    Edge(px, py, dx, dy) {
        loop 56 {
            px += dx, py += dy
            if IsPanel(PixAt(s, px, py))
                return A_Index
        }
        return 0
    }
    if !(l := Edge(x, y, -1, 0)) || !(r := Edge(x, y, 1, 0))
        return false
    cx := x + (r - l) // 2
    if !(u := Edge(cx, y, 0, -1)) || !(d := Edge(cx, y, 0, 1))
        return false
    if u + d < 40 || u + d > 58
        return false
    cy := y + (d - u) // 2
    l := Edge(cx, cy, -1, 0), r := Edge(cx, cy, 1, 0)
    if !l || !r || l + r < 40 || l + r > 58
        return false
    for d in [[-1, 0], [1, 0], [0, -1], [0, 1]] {
        ok := false
        loop 7
            if IsWhite(PixAt(s, cx + d[1] * (9 + A_Index), cy + d[2] * (9 + A_Index)))
                ok := true
        if !ok || !IsDisc(PixAt(s, cx + d[1] * 19, cy + d[2] * 19))
            return false
    }
    return {x: cx, y: cy}
}

; Plays the reel bar: keep the teal zone over the fish. Hold = up, release = down.
Reel() {
    global landed, lost, lastCatch, quietFrom
    start := A_TickCount, lastSeen := 0, bx := 0, size := 0, prev := 0
    fish := "", fishAt := 0, prevE := "", prevT := 0, vel := 0.0
    frames := 0, inside := 0, seen := 0, white := 0, won := 0, failed := 0, odd := 0, lookAt := 0, trace := ""
    while running && WinActive(WIN) {
        now := A_TickCount
        if !bx {
            bar := FindBar()
            ; two matching readings in a row, so a half faded-in bar isn't measured
            if bar && prev && Abs(bar.size - prev.size) < bar.size * 0.05
                bx := bar.x, size := bar.size
            prev := bar
            if !bx {
                if now - start > 3000 {
                    Log_("reel bar never appeared")
                    break
                }
                Sleep 5
                continue
            }
        }
        r := ReadBar(bx, size)
        won += r.won, failed += r.failed
        if won >= 4 || failed >= 4       ; track turned green / red: it's over
            break
        if r.zone = "" {
            if now - Max(lastSeen, start) > 150 && now >= lookAt {    ; was the bar measured wrong? Look again
                lookAt := now + 300, bar := FindBar()
                if bar && (Abs(bar.size - size) > size * 0.05 || Abs(bar.x - bx) > size * 0.05) {
                    Log_("measured the reel bar again: " size " -> " bar.size)
                    bx := bar.x, size := bar.size, fish := "", prevE := ""
                }
            }
            if lastSeen && now - lastSeen > (bar ? 1500 : 500)
                break
            if !lastSeen && now - start > 3000
                break
            if now - lastSeen > 150
                Hold(false)
            Sleep 5
            continue
        }
        lastSeen := now, bx := r.bx, frames++
        if r.fish != "" {
            seen++, white += r.white
            if CanSwim(r.fish, fish, now - fishAt, size)
                fish := r.fish, fishAt := now
            else
                odd++
        }
        if fish = "" || now - fishAt > 400 {
            Sleep 5
            continue
        }
        e := r.zone - fish                 ; > 0 : zone is below the fish
        if prevE != "" && now > prevT {
            dt := (now - prevT) / 1000
            k := 1 - Exp(-dt / 0.05)
            vel += k * ((e - prevE) / dt - vel)
        }
        prevE := e, prevT := now
        Hold(e + vel * cfg.lead / 1000 > 0)
        if Abs(e) < r.half
            inside++
        if tracing
            trace .= now - start " e=" Round(e) " v=" Round(vel) " half=" Round(r.half) " hold=" held "`n"
        Sleep 5
    }
    Hold(false)
    if frames {
        ok := won > failed
        if ok
            landed++, lastCatch := quietFrom := A_TickCount
        else
            lost++
        Log_((ok ? "LANDED" : "lost") " after " A_TickCount - start " ms, frames=" frames " on fish=" Round(100 * inside / frames) "%" (odd ? ", odd readings=" odd : ""))
    }
    if frames && won > failed && white * 2 > seen
        WhiteLanded()
    if tracing
        FileAppend trace "----`n", A_ScriptDir "\trace.txt"
}

; A fish swims, it can't jump across the bar. The longer it hasn't been seen, the
; further it may have got, so a wrong first reading fixes itself within half a second.
CanSwim(y, from, ms, size) => from = "" || Abs(y - from) < size * (0.08 + 0.002 * ms)

Hold(on) {
    global held
    if on = held
        return
    Send on ? "{LButton down}" : "{LButton up}"
    held := on
}
ReleaseAll() {
    Hold(false)
    Send "{e up}{i up}{w up}{s up}{a up}{d up}{Space up}{Left up}{Right up}{o up}{q up}"
}

IsTeal(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    return g > 90 && g < 185 && g >= b - 4 && g > r + 28 && b > r + 24
}

; How much a pixel counts as fish. The rod's gold handle swings across the bar, so
; gold counts for half: the handle scores low, but a gold fish is still seen.
Fishy(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF, mx := Max(r, g, b)
    if PaleFish(r, g, b)
        return 1
    if mx < 110 || mx - Min(r, g, b) < 60 || IsTeal(c)
        return 0
    return r >= g && g > b + 25 && g > r * 0.6 ? 0.5 : 1
}

; The rare white fish is a very pale pink. The frame of the bar is as light, but cream.
PaleFish(r, g, b) => r >= 150 && r - g >= 14 && r - g < 75 && b >= g && r >= b - 4

; The cream frame around the bar.
IsFrame(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    return r > 170 && r >= g && g >= b && r - b > 7 && r - b < 45
}

; Finds the reel bar: {x, size} in window pixels (size = track height), or 0.
; The bar is a long vertical strip that is dark except for the teal zone and the fish.
FindBar() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w * BAR_BOX.x1), y0 := Round(h * BAR_BOX.y1)
    s := Snap(x0, y0, Round(w * (BAR_BOX.x2 - BAR_BOX.x1)), Round(h * (BAR_BOX.y2 - BAR_BOX.y1)))
    need := h * 0.09, groups := [], x := 0
    while x < s.w {
        first := -1, lastY := 0, teal := 0, dark := 0, long := 0, y := 0
        while y < s.h {
            c := NumGet(s.bits + (y * s.w + x) * 4, "uint")
            isT := IsTeal(c)
            if isT || (Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) <= 50 && (c & 0xFF) > 25) {
                if first < 0 || y - lastY > h * 0.022
                    first := y, teal := 0, dark := 0
                lastY := y, teal += isT, dark += !isT
                if teal >= 4 && dark * 4 > (lastY - first) * 0.35 && lastY - first >= need
                    long := Max(long, lastY - first)
            } else if IsFrame(c)
                first := -1
            y += 4
        }
        if long {
            k := groups.Length ? groups[groups.Length] : 0
            if !k || x - k.last > Max(20, 0.1 * Max(k.size, long))
                groups.Push(k := {size: 0, last: x, cols: []})
            k.size := Max(k.size, long), k.last := x, k.cols.Push(x)
        }
        x += 5
    }
    Free(s)
    top := 0, bar := 0
    for k in groups {
        if k.cols.Length * k.size > top
            top := k.cols.Length * k.size, bar := {x: x0 + Round((k.cols[1] + k.last) / 2), size: k.size}
    }
    return bar
}

; Reads the zone centre, the fish, and whether the track shows win (green) or fail (red).
; Every distance is relative to the track height, so any camera zoom works.
ReadBar(bx, size) {
    WinGetClientPos , , &w, &h, WIN
    u := size / 170, sx := Max(1, Round(3 * u)), sy := Max(1, Round(2 * u)), sf := Max(1, Round(u))
    hw := Round(27 * u), x0 := bx - hw, y0 := Round(h * BAR_BOX.y1)
    s := Snap(x0, y0, hw * 2, Round(h * (BAR_BOX.y2 - BAR_BOX.y1)))
    out := {zone: "", fish: "", half: 0, bx: bx, won: 0, failed: 0}

    ; zone = tallest cluster of rows holding a run of teal near the bar's x
    top := -1, bot := 0, sumX := 0, rows := 0, bTop := 0, bBot := 0, bX := 0, bRows := 0, y := 0, cut := false
    while y < s.h {
        run := 0, bestRun := 0, endX := 0, x := 0, p := s.bits + y * s.w * 4
        while x < s.w {
            if IsTeal(NumGet(p + x * 4, "uint")) {
                run++
                if run > bestRun
                    bestRun := run, endX := x
            } else
                run := 0
            x += sx
        }
        cx := endX - (bestRun - 1) * sx / 2, edge := 0
        loop 5
            edge += IsFrame(NumGet(p + Round(hw + (A_Index * 2 - 2) * u) * 4, "uint"))
        if edge >= 4
            cut := true
        if bestRun >= 3 && bestRun * sx <= 27 * u && Abs(cx - hw) < 12 * u {     ; wider is ice
            if top < 0 || cut || y - bot > 22 * u
                top := y, sumX := 0, rows := 0, cut := false
            bot := y, sumX += cx, rows++
            if rows > bRows
                bRows := rows, bTop := top, bBot := bot, bX := sumX / rows
        }
        y += sy
    }
    if bRows < 5 {
        Free(s)
        return out
    }
    out.zone := (bTop + bBot) / 2, out.half := (bBot - bTop) / 2, out.bx := Round(x0 + bX)

    ; walk from the zone to both end caps. The right half of the track shows the caps and
    ; the win/fail colour (the rod's handle swings over the left half); fish use both halves
    cols := [], left := []
    for k in [-5, -3, -1]
        left.Push(Max(0, Round(bX + k * u)))
    for k in [1, 3, 5, 7]
        cols.Push(Min(s.w - 1, Round(bX + k * u)))
    lim := size * 1.1, hits := Map(), pales := Map(), green := 0, red := 0, lo := bBot, hi := bTop
    for dir in [-1, 1] {
        y := dir < 0 ? bBot : bBot + sf
        while y >= 0 && y < s.h && Abs(y - out.zone) < lim {
            bright := 0, pale := 0, n := 0
            for x in cols {
                c := NumGet(s.bits + (y * s.w + x) * 4, "uint")
                r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
                mx := Max(r, g, b), mn := Min(r, g, b)
                if PaleFish(r, g, b)
                    pale++, n++
                else if r > 180 && r >= g && g - b < 30 && mx - mn < 130
                    bright++
                else if q := Fishy(c)
                    n += q
                else if r > 50 && r < 90 && g < 45 && b < 50
                    red++
                else if g > 62 && g < 105 && r < 66 && b > 60 && b < 92 && g > r + 14
                    green++
            }
            if bright >= 3 && bright + pale = 4
                break
            for x in left {
                c := NumGet(s.bits + (y * s.w + x) * 4, "uint")
                n += Fishy(c), pale += PaleFish((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
            }
            if n
                hits[y] := n, pales[y] := pale
            lo := Min(lo, y), hi := Max(hi, y)
            y += dir * sf
        }
    }
    Free(s)
    area := 4 * Max(1, (hi - lo) / sf)
    out.won := green > area * 0.35 ? 1 : 0
    out.failed := red > area * 0.35 ? 1 : 0

    out.white := 0, strong := 0
    for y0_, n0 in hits {
        n := 0, sum := 0
        loop 18 {
            yy := y0_ + (A_Index - 1) * sf
            if hits.Has(yy)
                n += hits[yy] - pales[yy], sum += (hits[yy] - pales[yy]) * yy
        }
        if n > strong
            strong := n, at := sum / n
    }
    ; fish = densest fish-sized group of coloured pixels
    best := 0
    for y0_, n0 in hits {
        n := 0, sum := 0, pale := 0
        loop 18 {
            yy := y0_ + (A_Index - 1) * sf
            if hits.Has(yy)
                n += hits[yy], sum += hits[yy] * yy, pale += pales[yy]
        }
        if n > best
            best := n, out.fish := sum / n, out.white := pale > n * 0.6
    }
    if best < 8
        out.fish := ""
    if strong >= STRONG_FISH && out.white
        out.fish := at, out.white := 0
    return out
}
SetState(s, ms) {
    global state, stateUntil
    state := s, stateUntil := A_TickCount + ms
}
Stats() => "landed " landed " / hooked " hooked (cfg.hop && cfg.hopHits ? " / hits " hits " of " cfg.hopHits : hits ? " / hits " hits : "")

MinRed() {
    WinGetClientPos , , , &h, WIN
    return Max(6, MIN_RED * (h / 1080) ** 2)
}

; Counts saturated red pixels above the character (the "!").
CountRed() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(Round(w * BITE_BOX.x1), Round(h * BITE_BOX.y1), Round(w * (BITE_BOX.x2 - BITE_BOX.x1)), Round(h * (BITE_BOX.y2 - BITE_BOX.y1)))
    n := 0, y := 0
    while y < s.h {
        p := s.bits + y * s.w * 4, last := p + s.w * 4
        while p < last {
            c := NumGet(p, "uint")
            if ((c >> 16) & 0xFF) >= 220 && ((c >> 8) & 0xFF) <= 50 && (c & 0xFF) <= 50
                n++
            p += 12
        }
        y += 3
    }
    Free(s)
    return n
}

; Copies part of the Roblox window into memory. Pixels are 0xRRGGBB uints at bits.
Snap(x, y, w, h) {
    WinGetClientPos &wx, &wy, , , WIN
    w := Max(1, w), h := Max(1, h)
    bi := Buffer(40, 0)
    NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", 32, bi)
    dc := DllCall("GetDC", "ptr", 0, "ptr")
    mem := DllCall("CreateCompatibleDC", "ptr", dc, "ptr")
    bmp := DllCall("CreateDIBSection", "ptr", dc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
    old := DllCall("SelectObject", "ptr", mem, "ptr", bmp, "ptr")
    DllCall("BitBlt", "ptr", mem, "int", 0, "int", 0, "int", w, "int", h, "ptr", dc, "int", wx + x, "int", wy + y, "uint", 0xCC0020)
    DllCall("GdiFlush")
    DllCall("ReleaseDC", "ptr", 0, "ptr", dc)
    return {bits: bits, w: w, h: h, mem: mem, bmp: bmp, old: old}
}
Free(s) {
    DllCall("SelectObject", "ptr", s.mem, "ptr", s.old)
    DllCall("DeleteObject", "ptr", s.bmp)
    DllCall("DeleteDC", "ptr", s.mem)
}

; ===================== gingerbread counter =====================

; Reads a number from pixels (top-down BGRA) with the text reader built into
; Windows. Returns "" if nothing readable. The text is white, so everything
; else is dropped first and the picture is enlarged.
ReadNumber(bits, w, h, zoom, thr, pad) {
    W2 := w * zoom + pad * 2, H2 := h * zoom + pad * 2
    img := Buffer(W2 * H2 * 4, 0xFF)
    y := 0
    while y < h * zoom {
        fy := y / zoom, y0 := Integer(fy), y1 := Min(h - 1, y0 + 1), ty := fy - y0
        x := 0
        while x < w * zoom {
            fx := x / zoom, x0 := Integer(fx), x1 := Min(w - 1, x0 + 1), tx := fx - x0
            v := (Lum(bits, w, x0, y0) * (1 - tx) + Lum(bits, w, x1, y0) * tx) * (1 - ty)
               + (Lum(bits, w, x0, y1) * (1 - tx) + Lum(bits, w, x1, y1) * tx) * ty
            if v > thr
                NumPut("uint", 0xFF000000, img, ((y + pad) * W2 + x + pad) * 4)
            x++
        }
        y++
    }
    text := OcrText(img, W2, H2)
    for pair in [["[OoQD]", "0"], ["[Il|!i]", "1"], ["[Ss]", "5"], ["[Zz]", "2"], ["B", "8"]]
        text := RegExReplace(text, pair[1], pair[2])
    text := RegExReplace(text, "[\s,.]")
    return RegExMatch(text, "(\d{1,9})\D*$", &m) ? Integer(m[1]) : ""
}
Lum(bits, w, x, y) {
    c := NumGet(bits + (y * w + x) * 4, "uint")
    return Min((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
}

; Windows.Media.Ocr through COM. "words" (an array) also gets every word and its place.
OcrText(img, w, h, words := 0) {
    static engine := 0, bufs := 0, bmps := 0
    if !engine {
        f := WinRtFactory("Windows.Media.Ocr.OcrEngine", "{5BFFA85A-3384-3540-9940-699120D428A8}")
        ComCall(10, f, "ptr*", &e := 0)                 ; TryCreateFromUserProfileLanguages
        if !e
            throw Error("Windows has no text recognition language installed")
        engine := e
        bufs := WinRtFactory("Windows.Security.Cryptography.CryptographicBuffer", "{320B7E22-3CB0-4CDF-8663-1D28910065EB}")
        bmps := WinRtFactory("Windows.Graphics.Imaging.SoftwareBitmap", "{DF0385DB-672F-4A9D-806E-C2442F343E86}")
    }
    ComCall(9, bufs, "uint", img.Size, "ptr", img, "ptr*", &buf := 0)            ; CreateFromByteArray
    ComCall(9, bmps, "ptr", buf, "int", 87, "int", w, "int", h, "ptr*", &bmp := 0) ; CreateCopyFromBuffer (Bgra8)
    ComCall(6, engine, "ptr", bmp, "ptr*", &op := 0)                             ; RecognizeAsync
    info := ComObjQuery(op, "{00000036-0000-0000-C000-000000000046}")            ; IAsyncInfo
    end := A_TickCount + 2000
    loop {
        ComCall(7, info, "int*", &status := 0)
        if status || A_TickCount > end
            break
        Sleep 5
    }
    text := ""
    if status = 1 {
        ComCall(8, op, "ptr*", &res := 0)
        ComCall(8, res, "ptr*", &hs := 0)
        text := StrGet(DllCall("combase\WindowsGetStringRawBuffer", "ptr", hs, "uint*", &n := 0, "ptr"), "UTF-16")
        DllCall("combase\WindowsDeleteString", "ptr", hs)
        if words {
            ComCall(6, res, "ptr*", &lines := 0), ComCall(7, lines, "uint*", &ln := 0)
            loop ln {
                ComCall(6, lines, "uint", A_Index - 1, "ptr*", &line := 0)
                ComCall(6, line, "ptr*", &ws := 0), ComCall(7, ws, "uint*", &wn := 0)
                loop wn {
                    ComCall(6, ws, "uint", A_Index - 1, "ptr*", &wd := 0)
                    ComCall(6, wd, "ptr", rc := Buffer(16)), ComCall(7, wd, "ptr*", &hs := 0)
                    words.Push({t: StrGet(DllCall("combase\WindowsGetStringRawBuffer", "ptr", hs, "uint*", &n := 0, "ptr"), "UTF-16")
                        , x: NumGet(rc, 0, "float"), y: NumGet(rc, 4, "float"), w: NumGet(rc, 8, "float"), h: NumGet(rc, 12, "float")})
                    DllCall("combase\WindowsDeleteString", "ptr", hs), ObjRelease(wd)
                }
                ObjRelease(ws), ObjRelease(line)
            }
            ObjRelease(lines)
        }
        ObjRelease(res)
    }
    for p in [op, bmp, buf]
        ObjRelease(p)
    return text
}
WinRtFactory(cls, iid) {
    DllCall("combase\WindowsCreateString", "wstr", cls, "uint", StrLen(cls), "ptr*", &hs := 0, "hresult")
    g := Buffer(16)
    DllCall("ole32\CLSIDFromString", "wstr", iid, "ptr", g, "hresult")
    DllCall("combase\RoGetActivationFactory", "ptr", hs, "ptr", g, "ptr*", &f := 0, "hresult")
    DllCall("combase\WindowsDeleteString", "ptr", hs)
    return f
}

; Reads the counter; a value only counts once it has been seen twice in a row.
UpdateGold() {
    loop 3 {
        v := ReadGold()
        if v = "" || v = gold
            return
        if TakeGold(v)
            return
        Sleep 200
    }
}
; The text reader skips numbers of one or two digits. So it gets the number three times, close
; together, and only three equal ones count.
ReadShort(s, zoom := 2, thr := 190, gap := 8, pad := 30) {
    x0 := s.w, x1 := -1, y0 := s.h, y1 := -1
    loop s.h {
        y := A_Index - 1
        loop s.w
            if Lum(s.bits, s.w, A_Index - 1, y) > thr
                x0 := Min(x0, A_Index - 1), x1 := Max(x1, A_Index - 1), y0 := Min(y0, y), y1 := y
    }
    if x1 < 0 || x1 - x0 > (y1 - y0) * 3        ; nothing there, or a longer number
        return ""
    tw := (x1 - x0 + 1) * zoom, th := (y1 - y0 + 1) * zoom, W2 := (tw + gap) * 3 + pad * 2, H2 := th + pad * 2, img := Buffer(W2 * H2 * 4, 0xFF)
    loop th {
        row := A_Index - 1, fy := row / zoom, ya := y0 + Integer(fy), yb := Min(s.h - 1, ya + 1), ty := fy - Integer(fy)
        loop tw {
            col := A_Index - 1, fx := col / zoom, xa := x0 + Integer(fx), xb := Min(s.w - 1, xa + 1), tx := fx - Integer(fx)
            v := (Lum(s.bits, s.w, xa, ya) * (1 - tx) + Lum(s.bits, s.w, xb, ya) * tx) * (1 - ty)
               + (Lum(s.bits, s.w, xa, yb) * (1 - tx) + Lum(s.bits, s.w, xb, yb) * tx) * ty
            if v > thr
                loop 3
                    NumPut("uint", 0xFF000000, img, ((row + pad) * W2 + pad + col + (A_Index - 1) * (tw + gap)) * 4)
        }
    }
    text := RegExReplace(OcrText(img, W2, H2), "[\s,.]"), part := SubStr(text, 1, StrLen(text) // 3)
    return part != "" && IsDigit(part) && part part part = text ? Integer(part) : ""
}
ReadGold() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(Round(w * GOLD_BOX.x1), Round(h * GOLD_BOX.y1), Round(w * (GOLD_BOX.x2 - GOLD_BOX.x1)), Round(h * (GOLD_BOX.y2 - GOLD_BOX.y1)))
    v := ""
    try {
        v := ReadNumber(s.bits, s.w, s.h, 2, 190, 20)
        if v = ""
            v := ReadNumber(s.bits, s.w, s.h, 3, 150, 20)
        if v = ""
            v := ReadShort(s)
    } catch as e {
        static told := false
        if !told
            Log_("can't read gingerbread: " e.Message), told := true
    }
    Free(s)
    return v
}
TakeGold(v) {
    global gold, goldTry, goldTries, earned
    goldTries := v = goldTry ? goldTries + 1 : 1, goldTry := v
    jump := gold = "" ? 0 : v - gold
    if goldTries < (jump < 0 || jump > 1000 ? 3 : 2)   ; odd jumps need more proof
        return false
    static before := ""                 ; the number before a drop (mostly a misread)
    gain := jump
    if jump < 0
        before := before = "" ? gold : before
    else if before != "" {
        if v >= before                  ; it was misread: count from the number before it
            gain := v - before
        before := ""
    }
    if gain > 0 && gain <= 1000 && running
        earned += gain
    Log_("gingerbread " (gold = "" ? "" : gold " -> ") v)
    gold := v, goldTries := 0
    return true
}
IdleGold() {
    if !running && WinActive(WIN)
        UpdateGold()
}

; ===================== stats =====================

ActiveTime() => activeMs + (running ? A_TickCount - runFrom : 0)
PerHour(n) => ActiveTime() < 60000 ? "-" : Num(Round(n * 3600000 / ActiveTime()))
Clock(ms) => Format("{}:{:02}:{:02}", ms // 3600000, Mod(ms // 60000, 60), Mod(ms // 1000, 60))
Num(n) => n = "" ? "?" : RegExReplace(n, "(?<=\d)(?=(\d{3})+$)", ",")
CatchAgo() => lastCatch ? Clock(A_TickCount - lastCatch) " ago" : "none yet"

; Every few seconds: ping if nothing was caught for too long, send the report.
Watchdog() {
    global quietFrom, nextReport
    if !running || reeling
        return
    if cfg.alertMin > 0 && A_TickCount - quietFrom >= cfg.alertMin * 60000 {
        quietFrom := A_TickCount        ; ping again after another quiet spell
        Log_("ALERT: nothing caught for " cfg.alertMin " minutes (" status ")")
        Notify("Nothing caught for " cfg.alertMin " minutes", 0xED4245, true)
    }
    if cfg.reportMin > 0 && A_TickCount >= nextReport {
        nextReport := A_TickCount + cfg.reportMin * 60000
        Notify("Fishing report", 0x5865F2)
    }
}

; ===================== Discord =====================

Notify(title, colour, ping := false) {
    if cfg.webhook = ""
        return
    fields := ""
    for f in [["Fish landed", Num(landed) " of " Num(hooked) " hooked"], ["Fish per hour", PerHour(landed)]
        , ["Last catch", CatchAgo()], ["Gingerbread", Num(gold)], ["Gingerbread per hour", PerHour(earned)]
        , ["Fishing time", Clock(ActiveTime())], ["Status", status]]
        fields .= (fields = "" ? "" : ",") '{"name":"' Json(f[1]) '","value":"' Json(f[2]) '","inline":true}'
    who := ping && cfg.userId != "" ? cfg.userId : ""
    body := '{"username":"TSB Fishing Macro","content":"' (who ? "<@" who "> " Json(title) : "") '",'
        . '"allowed_mentions":{"parse":[],"users":[' (who ? '"' who '"' : "") ']},'
        . '"embeds":[{"title":"' Json(title) '","color":' colour ',"fields":[' fields ']}]}'
    try {
        r := ComObject("WinHttp.WinHttpRequest.5.1")
        r.Open("POST", cfg.webhook, true)       ; async, so fishing never waits for it
        r.SetTimeouts(5000, 5000, 5000, 10000)
        r.SetRequestHeader("Content-Type", "application/json")
        r.Send(body)
        hooks.Push({r: r, title: title, until: A_TickCount + 20000})
    } catch as e
        Log_("Discord message failed: " CleanError(e))
}
PollHooks() {
    if reeling
        return
    i := hooks.Length
    while i > 0 {
        k := hooks[i]
        try {
            if k.r.WaitForResponse(0) {
                code := k.r.Status
                Log_(code < 300 ? "Discord message sent: " k.title : "Discord refused the message (" code ")"
                    . (code = 404 || code = 401 ? ": the webhook was deleted or is wrong" : code = 429 ? ": too many messages" : ""))
                hooks.RemoveAt(i)
            } else if A_TickCount > k.until {
                Log_("Discord message timed out: " k.title)
                hooks.RemoveAt(i)
            }
        } catch as e {
            Log_("Discord message failed: " CleanError(e))
            hooks.RemoveAt(i)
        }
        i--
    }
}
CleanError(e) => Trim(RegExReplace(RegExReplace(e.Message, "https?://\S+", "<link>"), "\s+", " "))
Json(s) {
    out := ""
    loop parse String(s) {
        c := Ord(A_LoopField)
        if A_LoopField = '"' || A_LoopField = "\"
            out .= "\" A_LoopField
        else if c < 32 || c > 126 {
            if c > 0xFFFF
                out .= Format("\u{:04x}\u{:04x}", 0xD800 + ((c - 0x10000) >> 10), 0xDC00 + ((c - 0x10000) & 0x3FF))
            else
                out .= Format("\u{:04x}", c)
        } else
            out .= A_LoopField
    }
    return out
}

; ===================== settings =====================

LoadSettings() {
    c := {}
    c.webhook := IniRead(INI, "discord", "webhook", "")
    c.userId := IniRead(INI, "discord", "userId", "")
    c.alertMin := ToNum(IniRead(INI, "discord", "alertMinutes", 15), 15)
    c.reportMin := ToNum(IniRead(INI, "discord", "reportMinutes", 60), 60)
    c.startStop := IniRead(INI, "discord", "startStop", 1) = 1
    c.whitePing := IniRead(INI, "discord", "whitePing", 1) = 1
    for key, start in Map("autoWalk", 1, "dash", 1, "showPath", 1, "hop", 0, "rejoin", 0, "hopOut", 1, "openPresents", 1, "emotePing", 1, "dropOld", 1)
        c.%key% := IniRead(INI, "preferences", key, start) = 1
    for k in Tuning()                       ; milliseconds, a wrong value in the file falls back to the normal one
        v := ToNum(IniRead(INI, "tuning", k.key, k.normal), k.normal), c.%k.key% := v < k.min || v > k.max ? k.normal : Integer(v)
    c.hopMax := Min(14, Max(1, Integer(ToNum(IniRead(INI, "preferences", "hopMax", 3), 3))))
    c.hopHits := Integer(ToNum(IniRead(INI, "preferences", "hopHits", 5), 5))
    c.hopMin := Integer(ToNum(IniRead(INI, "preferences", "hopMin", 0), 0))
    c.privLink := IniRead(INI, "preferences", "privLink", "")
    c.emote := "", want := IniRead(INI, "preferences", "emote", "")
    for e in Emotes()
        if e = want
            c.emote := e
    if PrivateJoin(c.privLink) = ""
        c.privLink := ""
    if !WebhookOk(c.webhook)
        c.webhook := ""
    if !RegExMatch(c.userId, "^\d{17,20}$")
        c.userId := ""
    return c
}
ToNum(v, fallback) => IsNumber(v) && v >= 0 ? Number(v) : fallback
WebhookOk(u) => RegExMatch(u, "^https://((ptb|canary)\.)?discord(app)?\.com/api/(v\d+/)?webhooks/\d+/[\w-]+$") > 0

SaveSettings(*) {
    global cfg, nextReport
    hook := Trim(ui.webhook.Value), id := RegExReplace(ui.userId.Value, "[<@!>\s]")
    if hook != "" && !WebhookOk(hook)
        return Say("That isn't a Discord webhook link. In Discord: channel settings > Integrations > Webhooks > Copy Webhook URL.")
    if id != "" && !RegExMatch(id, "^\d{17,20}$")
        return Say("The user ID should be 17 to 20 digits. In Discord: turn on Developer Mode, right-click your name > Copy User ID.")
    for box in [ui.alertMin, ui.reportMin]
        if !IsInteger(box.Value) || box.Value < 0
            return Say("Minutes must be a whole number. Use 0 to turn one off.")
    try {
        DirCreate DATADIR
        IniWrite hook, INI, "discord", "webhook"
        IniWrite id, INI, "discord", "userId"
        IniWrite ui.alertMin.Value, INI, "discord", "alertMinutes"
        IniWrite ui.reportMin.Value, INI, "discord", "reportMinutes"
        IniWrite ui.startStop.Value, INI, "discord", "startStop"
        IniWrite ui.whitePing.Value, INI, "discord", "whitePing"
    } catch as e
        return Say("Couldn't save: " e.Message)
    cfg := LoadSettings(), ui.userId.Value := id
    nextReport := A_TickCount + cfg.reportMin * 60000
    Say("Saved.")
    Log_("settings saved")
    return true
}
TestWebhook(*) {
    if !SaveSettings()
        return
    if cfg.webhook = ""
        return Say("Paste a webhook link first.")
    Notify("Test message: the webhook works", 0x5865F2, true)
    Say("Sent. Check Discord; the Log page shows if it was refused.")
}
Say(text) {
    ui.note.Value := text
    return false
}

; ===================== window =====================

BuildUi() {
    global ui, hud, hudText
    g := Gui("-MaximizeBox", "TSB Fishing Macro")
    g.BackColor := "14171D"
    g.MarginX := 0, g.MarginY := 0
    g.SetFont("s10 cE6E8EC", "Segoe UI")
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "int", 20, "int*", 1, "int", 4)
    ui := {g: g, pages: [[], [], [], [], [], [], []], tabs: []}

    for i, k in [["Fishing", 16, 62], ["Preferences", 83, 88], ["Tuning", 176, 58], ["Discord", 239, 62], ["Log", 306, 46]]
        ui.tabs.Push(Button_(g, k[2], 14, k[3], 30, k[1], ShowPage.Bind(i)))

    ; --- fishing ---
    p := ui.pages[1]
    ui.status := Put(p, "Text", "x16 y60 w408 h24 +0x200", "")
    ui.cards := Map()
    for i, name in ["Fish landed", "Fish per hour", "Gingerbread", "Gingerbread per hour", "Fishing time", "Last catch"] {
        x := 16 + Mod(i - 1, 2) * 208, y := 94 + ((i - 1) // 2) * 78
        Put(p, "Text", Format("x{} y{} w200 h70 Background1D212A", x, y), "")
        g.SetFont("s9 c98A0AE")
        Put(p, "Text", Format("x{} y{} w176 h18 Background1D212A", x + 12, y + 9), name)
        g.SetFont("s15 cFFFFFF")
        ui.cards[name] := Put(p, "Text", Format("x{} y{} w176 h30 Background1D212A", x + 12, y + 30), "-")
        g.SetFont("s10 cE6E8EC")
    }
    ui.start := Button_(g, 16, 330, 408, 36, "Start (F6)", (*) => Toggle(), "2E7D4F", p)
    g.SetFont("s9 c98A0AE")
    Put(p, "Text", "x16 y371 w408 h34", "F6 starts and pauses, F7 quits. It walks to the lake by itself.`nIt only fishes while Roblox is the active window.")
    g.SetFont("s10 cE6E8EC")

    BuildPrefs(g, ui.pages[2])
    BuildTuning(g, ui.pages[3])

    ; --- discord ---
    p := ui.pages[4]
    Put(p, "Text", "x16 y60 w408 h20", "Webhook link (keep this private)")
    ui.webhook := Put(p, "Edit", "x16 y82 w408 h26 Password Background1D212A -E0x200", cfg.webhook)
    Put(p, "Text", "x16 y120 w408 h20", "Your Discord user ID (who gets pinged)")
    ui.userId := Put(p, "Edit", "x16 y142 w408 h26 Background1D212A -E0x200", cfg.userId)
    Put(p, "Text", "x16 y183 w320 h20", "Ping me if nothing is caught for (minutes, 0 = off)")
    ui.alertMin := Put(p, "Edit", "x354 y180 w70 h26 Number Center Background1D212A -E0x200", cfg.alertMin)
    Put(p, "Text", "x16 y219 w320 h20", "Send a report every (minutes, 0 = off)")
    ui.reportMin := Put(p, "Edit", "x354 y216 w70 h26 Number Center Background1D212A -E0x200", cfg.reportMin)
    ui.startStop := Put(p, "Checkbox", "x16 y254 w408 h22" (cfg.startStop ? " Checked" : ""), "Also send a message when fishing starts or stops")
    ui.whitePing := Put(p, "Checkbox", "x16 y280 w408 h22" (cfg.whitePing ? " Checked" : ""), "Ping me when a white fish (a present) is caught")
    Button_(g, 16, 314, 200, 34, "Save", SaveSettings, "2E7D4F", p)
    Button_(g, 224, 314, 200, 34, "Save and send test", TestWebhook, "2A2F3A", p)
    g.SetFont("s9 c98A0AE")
    ui.note := Put(p, "Text", "x16 y360 w408 h66", "")
    g.SetFont("s9 cC9CED8", "Consolas")

    ; --- log ---
    p := ui.pages[5]
    ui.log := Put(p, "Edit", "x16 y60 w408 h316 ReadOnly VScroll Background1D212A -E0x200", "")
    DllCall("uxtheme\SetWindowTheme", "ptr", ui.log.Hwnd, "wstr", "DarkMode_Explorer", "ptr", 0)
    SendMessage(0xC5, 0, 0, ui.log)                       ; no length limit
    g.SetFont("s10 cE6E8EC", "Segoe UI")
    Button_(g, 16, 386, 130, 34, "Copy report", CopyReport, "2A2F3A", p)
    Button_(g, 155, 386, 130, 34, "Test detection", TestDetection, "2A2F3A", p)
    Button_(g, 294, 386, 130, 34, "Open log folder", (*) => Run('explorer.exe "' A_ScriptDir '"'), "2A2F3A", p)

    ; --- issues (button in the bottom right corner, on every page) ---
    p := ui.pages[6]
    Put(p, "Text", "x16 y64 w408 h22", "If you encounter any issues, please DM on Discord:")
    Put(p, "Text", "x16 y94 w408 h56 Background1D212A", "")
    g.SetFont("s15 cFFFFFF")
    Put(p, "Text", "x28 y106 w270 h32 +0x200 Background1D212A", HELP_NAME)
    g.SetFont("s10 cE6E8EC")
    Button_(g, 304, 106, 108, 32, "Copy name", (c, *) => (A_Clipboard := HELP_NAME, Flash(c)), "2A2F3A", p)
    Put(p, "Text", "x16 y168 w408 h44", "Explain the issue and please add the log of the run:`nwhat happened, and what you expected to happen.")
    Put(p, "Text", "x16 y226 w408 h44", "Press Copy log and paste it into the DM, or press Open log folder and send the file tsb-fishing.log.")
    Button_(g, 16, 282, 200, 40, "Copy log", CopyReport, "2E7D4F", p)
    Button_(g, 224, 282, 200, 40, "Open log folder", (*) => Run('explorer.exe "' A_ScriptDir '"'), "2A2F3A", p)
    g.SetFont("s9 c98A0AE")
    Put(p, "Text", "x16 y338 w408 h70", "Do this before you restart the macro: a restart begins a new log and renames the last one to tsb-fishing.previous.log.`nThe log never contains your webhook link or user ID.")
    g.Add("Text", "x16 y486 w184 h30 +0x200", CREDIT "   |   Version " VERSION)
    g.SetFont("s10 cE6E8EC")
    ui.tabs.Push(Button_(g, 332, 486, 92, 30, "Issues", ShowPage.Bind(6)))
    ui.tabs.Push(Button_(g, 357, 14, 67, 30, "Credits", ShowPage.Bind(7)))
    BuildCredits(g, ui.pages[7])
    ui.update := Button_(g, 204, 486, 120, 30, "", InstallUpdate, "2E7D4F")      ; only shown when there is a new version
    ui.update.Visible := false

    g.OnEvent("Close", (*) => (Log_("window closed"), ExitApp()))
    ShowPage(1)
    g.Show("w440 h528 NoActivate")

    hud := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000020")  ; click-through, never takes focus
    hud.BackColor := "111111"
    hud.SetFont("s10 cWhite", "Segoe UI")
    hudText := hud.AddText("w420", "")
    hud.Show("NoActivate x10 y110")
    WinSetTransparent 210, hud
}
Put(page, kind, opts, text) {
    c := ui.g.Add(kind, opts, text)
    page.Push(c)
    return c
}
Button_(g, x, y, w, h, text, action, colour := "1D212A", page := 0) {
    c := g.Add("Text", Format("x{} y{} w{} h{} Center +0x200 Background{}", x, y, w, h, colour), text)
    c.OnEvent("Click", action)
    c.OnEvent("DoubleClick", (*) => 0)
    if page
        page.Push(c)
    return c
}
ShowPage(n, *) {
    for i, page in ui.pages {
        for c in page
            c.Visible := i = n
        ui.tabs[i].Opt("Background" (i = n ? "3A4252" : "1D212A"))
        ui.tabs[i].Redraw()
    }
    end := SendMessage(0xE, 0, 0, ui.log)          ; show the newest lines, nothing selected
    SendMessage(0xB1, end, end, ui.log)
    SendMessage(0xB7, 0, 0, ui.log)
}
Refresh() {
    static wasRunning := ""
    if reeling
        return
    vals := Map("Fish landed", Num(landed) (hooked ? "  of " Num(hooked) : ""), "Fish per hour", PerHour(landed)
        , "Gingerbread", Num(gold) (earned ? "  (+" Num(earned) ")" : ""), "Gingerbread per hour", PerHour(earned)
        , "Fishing time", Clock(ActiveTime()), "Last catch", CatchAgo())
    for name, v in vals
        SetText(ui.cards[name], v)
    SetText(ui.status, status)
    if running != wasRunning {
        wasRunning := running
        ui.start.Value := running ? "Pause (F6)" : "Start (F6)"
        ui.start.Opt("Background" (running ? "8A4B2A" : "2E7D4F"))
        ui.start.Redraw()
    }
}
SetText(c, v) {
    if c.Value != v
        c.Value := v
}
Hud_(s) {
    global status
    status := s
    t := s "   " Stats()
    if hudText.Value != t
        hudText.Value := t
}

; ===================== log =====================

Log_(s) {
    line := FormatTime(, "HH:mm:ss") "." Format("{:03}", A_MSec) " " s
    try FileAppend line "`n", LOGFILE
    logLines.Push(line)
    if logLines.Length > 600 {
        logLines.RemoveAt(1, 200)
        ui.log.Value := JoinLog()
    } else
        AddLine(line)
}
AddLine(line) {
    n := SendMessage(0xE, 0, 0, ui.log)
    SendMessage(0xB1, n, n, ui.log)
    EditPaste(line "`r`n", ui.log)
}
JoinLog() {
    t := ""
    for l in logLines
        t .= l "`r`n"
    return t
}
; What another player can send when something doesn't work. No webhook, no user ID.
CopyReport(button := 0, *) {
    A_Clipboard := "TSB fishing macro " VERSION "`r`nAutoHotkey " A_AhkVersion ", Windows " A_OSVersion
        . "`r`nScreen " A_ScreenWidth "x" A_ScreenHeight " at " Round(A_ScreenDPI / 96 * 100) "% scale, " MonitorGetCount() " monitor(s)"
        . "`r`nRoblox " RobloxInfo() "`r`nWebhook " (cfg.webhook = "" ? "not set" : "set") ", user ID " (cfg.userId = "" ? "not set" : "set")
        . ", ping " cfg.alertMin " min, report " cfg.reportMin " min`r`nLanded " landed ", lost " lost ", hooked " hooked
        . ", time " Clock(ActiveTime()) ", status: " status "`r`n`r`n" JoinLog()
    if button
        Flash(button)
}
; Shows "Copied" on a button for a moment.
Flash(button) {
    static names := Map()
    if !names.Has(button.Hwnd)
        names[button.Hwnd] := button.Value
    button.Value := "Copied"
    SetTimer(() => button.Value := names[button.Hwnd], -1500)
}
RobloxInfo() {
    if !WinExist(WIN)
        return "not open"
    WinGetClientPos &x, &y, &w, &h, WIN
    return "window " w "x" h " at " x "," y (WinActive(WIN) ? ", active" : ", in the background")
}
; Shows what the macro can see right now.
TestDetection(*) {
    if running
        return Log_("test: pause the macro first")
    if !WinExist(WIN)
        return Log_("test: Roblox isn't open")
    WinActivate WIN
    if !WinWaitActive(WIN, , 2)
        return Log_("test: couldn't bring Roblox to the front")
    Sleep 700
    bar := FindBar(), n := ReadGold()
    Log_("test: Roblox " RobloxInfo())
    Log_("test: fishing prompt " (FindPrompt() ? "found" : "not found"))
    Log_("test: red pixels " CountRed() " (a bite needs " Round(MinRed()) ")")
    Log_("test: reel bar " (bar ? "found, height " bar.size : "not found (normal unless reeling)"))
    Log_("test: present button " (FindPresent() ? "found" : "not found (normal without a present)"))
    Log_("test: gingerbread " (n = "" ? "not readable" : n))
    ui.g.Show()
}

HandleError(e, mode) {
    Log_("ERROR line " e.Line ": " CleanError(e) (e.Extra = "" ? "" : " [" SubStr(CleanError({Message: e.Extra}), 1, 80) "]"))
    if running && !WinExist(WIN) {          ; only because Roblox closed: wait for it, or open it again
        Log_("Roblox closed while fishing")
        ReleaseAll()
        SetState("zoom", 0)
        return 1
    }
    StopRun("error, see the Log page", true)
    return 1        ; logged instead of a popup
}
HandleExit(why, *) {
    ReleaseAll()
    Log_("closing (" why ")")
    if running
        StopRun("macro closed")
    end := A_TickCount + 3000
    while hooks.Length && A_TickCount < end {
        PollHooks()
        Sleep 50
    }
}

; ===================== updates =====================

; Looks for a newer version when the macro opens and every 6 hours. It only shows a
; button: nothing is downloaded or changed until that is clicked, and never while fishing.
; version.txt holds the newest version and the SHA-256 of each file.
CheckUpdate() {
    if UPDATE_URL = "" || upd.req || upd.ver != ""
        return
    try {
        r := ComObject("WinHttp.WinHttpRequest.5.1")
        r.Open("GET", UPDATE_URL "version.txt", true)       ; async, so fishing never waits for it
        r.SetTimeouts(5000, 5000, 5000, 10000)
        r.SetRequestHeader("Cache-Control", "no-cache")
        r.Send()
        upd.req := r, upd.until := A_TickCount + 30000
        SetTimer PollUpdate, 300
    } catch as e
        Log_("update check failed: " CleanError(e))
}
PollUpdate() {
    if reeling
        return
    try {
        if !upd.req.WaitForResponse(0) {
            if A_TickCount > upd.until
                throw Error("no answer")
            return
        }
        if upd.req.Status != 200
            throw Error("the server answered " upd.req.Status)
        t := upd.req.ResponseText
        if !RegExMatch(t, "m)^version=(\d{1,4}(?:\.\d{1,4}){1,2})\s*$", &v)
            throw Error("version.txt is not readable")
        if VerCompare(v[1], VERSION) > 0 {
            if !RegExMatch(t, "m)^" (A_IsCompiled ? "exe" : "ahk") "=([0-9a-fA-F]{64})\s*$", &h)
                throw Error("version.txt has no checksum")
            upd.ver := v[1], upd.sum := StrLower(h[1])
            Log_("version " v[1] " is available")
            ui.update.Value := "Update to " v[1], ui.update.Visible := true
        }
    } catch as e
        Log_("update check failed: " CleanError(e))
    upd.req := 0
    SetTimer PollUpdate, 0
}
InstallUpdate(*) {
    static busy := false
    if busy || upd.ver = ""
        return
    if running
        return Say_("Pause first (F6)")
    busy := true, tmp := A_ScriptFullPath ".new"
    ui.update.Value := "Downloading..."
    try {
        r := ComObject("WinHttp.WinHttpRequest.5.1")
        r.Open("GET", UPDATE_URL (A_IsCompiled ? "TSB-fishing-macro.exe" : "tsb-fishing.ahk"), true)
        r.SetTimeouts(5000, 5000, 10000, 30000)
        r.Send()
        end := A_TickCount + 60000
        while !r.WaitForResponse(0) {
            if A_TickCount > end
                throw Error("the download took too long")
            Sleep 50
        }
        if r.Status != 200
            throw Error("the server answered " r.Status)
        st := ComObject("ADODB.Stream")
        st.Type := 1, st.Open(), st.Write(r.ResponseBody), st.SaveToFile(tmp, 2), st.Close()
        if Sha256(FileRead(tmp, "RAW")) != upd.sum
            throw Error("the download doesn't match its checksum, so it was not installed")
        if running
            throw Error("fishing was started")
        ; a running exe can't be overwritten, but it can be renamed; this also keeps a backup
        SplitPath A_ScriptFullPath, , &folder, &ext, &name
        old := folder "\" name " (old)." ext
        FileMove A_ScriptFullPath, old, true
        try FileMove tmp, A_ScriptFullPath
        catch as e {
            FileMove old, A_ScriptFullPath
            throw e
        }
        Log_("updated to " upd.ver ", restarting")
        Run (A_IsCompiled ? "" : '"' A_AhkPath '" ') '"' A_ScriptFullPath '"'
        ExitApp
    } catch as e {
        try FileDelete tmp
        Log_("update failed: " CleanError(e))
        Say_("Failed, see Log")
        busy := false
    }
}
; The version from before an update lies next to this one, with (old) in its name. This one runs,
; so that one can go to the Recycle Bin. Only that exact file, and only if you want it.
DropOld() {
    static tries := 0
    SplitPath A_ScriptFullPath, , &folder, &ext, &name
    old := folder "\" name " (old)." ext
    if !cfg.dropOld || !FileExist(old) || InStr(FileExist(old), "D")
        return
    try {
        FileRecycle old
        Log_("moved the old version to the Recycle Bin")
    } catch as e {
        if ++tries < 4                          ; it may still be closing
            SetTimer DropOld, -5000
        else
            Log_("the old version could not be moved to the Recycle Bin")
    }
}
; Shows a short text on the update button for a moment.
Say_(text) {
    ui.update.Value := text
    SetTimer(() => ui.update.Value := "Update to " upd.ver, -2500)
}
Sha256(buf) {
    out := Buffer(32), hex := ""
    if DllCall("bcrypt\BCryptHash", "ptr", 0x41, "ptr", 0, "uint", 0, "ptr", buf, "uint", buf.Size, "ptr", out, "uint", 32, "uint")
        throw Error("can't check the download")
    loop 32
        hex .= Format("{:02x}", NumGet(out, A_Index - 1, "uchar"))
    return hex
}

; ===================== walking back to the lake =====================
; Tilts the camera down (so no sky is in view), turns until the lake's blue is seen, then
; walks to it, keeping it in the middle, until the Fish prompt shows.

; Is this pixel lake? The game has day and night, so it goes by the mix of colours, not by
; how bright they are. low = darker than this is the cliffs around the map, not the lake.
; tint = how blue the light is (0 = white, 1 = blue night). Blue light turns everything
; bluer, the leaderboard signs too, so then the lake has to be bluer still.
LakePix(c, low, tint, minBlue := 0) {
    b := c & 0xFF
    if tint > 2 {                       ; deep blue night: snow is as blue as the lake usually is
        r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF
        if tint > 3                     ; warm evening light: 3 + how red the grey ground is
            return b >= low && b <= 235 && r <= 0.78 * (tint - 3) * b && r >= 0.2 * b && g >= 1.08 * r && b >= 0.93 * g
        return b >= 28 && b <= 200 && r <= 0.8 * (tint - 2) * b && r >= 0.15 * b && g - r >= 0.18 * b && g <= 0.65 * b
    }
    if b < low || b > 228
        return false
    r := (c >> 16) & 0xFF, d := b - r
    if d < Max(minBlue, 0.185 + 0.255 * tint) * b || d > (0.48 + 0.14 * tint) * b
        return false
    g := (c >> 8) & 0xFF
    return g - r >= 0.12 * b && b - g <= (0.235 + 0.105 * tint) * b && g <= b + 4
}
; The tint of the light, from the greyest things on the ground. In the bluest nights it is
; 2 + how red the grey ground is (0.5 = half as red as blue), in yellow evening light 3 + that.
; Water is about 0.7 times as red as the ground in any light.
LightTint(bits, w, h) {
    n := [], cnt := 0, y := Round(h * 0.4), deep := [], all := 0
    loop 161
        n.Push(0), deep.Push(0)
    while y < h * 0.86 {
        x := 0
        while x < w {
            c := NumGet(bits + (y * w + x) * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
            mx := Max(r, g, b), x += 20
            if mx >= 25 && mx <= 250 && g - r < 0.18 * b && b     ; anything but water
                deep[Min(160, Round(100 * r / b)) + 1] += 1, all += 1
            if mx >= 25 && mx <= 250 && mx - Min(r, g, b) <= 0.4 * mx
                n[Min(120, Round(100 * r / b)) + 1] += 1, cnt += 1
        }
        y += 20
    }
    sum := 0
    for i, v in deep
        if all > 400 && (sum += v) >= all * 0.5 && i - 1 >= 112
            return 3 + Min(1.35, (i - 1) / 100)
        else if all > 400 && sum >= all * 0.5
            break
    sum := 0
    for i, v in deep
        if all > 150 && (sum += v) >= all * 0.6 {
            if i - 1 < 70
                return 2 + (i - 1) / 100
            break
        }
    sum := 0
    for i, v in n
        if (sum += v) >= cnt * 0.6
            return Min(1, Max(0, (0.96 - (i - 1) / 100) / 0.14))
    return 0
}
; The race gate shines white with a blue edge: is there such a light right next to this spot?
Glow(bits, w, h, x, y, cap) {
    a := w // 64
    for d in [[0, 0], [-a, 0], [a, 0], [0, -a], [0, a]] {
        px := x + d[1], py := y + d[2]
        if px < 0 || py < 0 || px >= w || py >= h
            continue
        c := NumGet(bits + (py * w + px) * 4, "uint")
        if (c & 0xFF) > cap && (c & 0xFF) > 1.6 * ((c >> 16) & 0xFF)
            return true                 ; the blue swirl in the square
        if (c & 0xFF) >= 238 && ((c >> 8) & 0xFF) >= 222 && (c & 0xFF) > ((c >> 16) & 0xFF) + 8
            return true
    }
    return false
}
; The usual brightness of the ground right now.
GroundLight(bits, w, h) {
    n := [], cnt := 0, y := Round(h * 0.45)
    loop 256
        n.Push(0)
    while y < h * 0.85 {
        x := 0
        while x < w {
            c := NumGet(bits + (y * w + x) * 4, "uint")
            n[Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) + 1] += 1, x += 24, cnt += 1
        }
        y += 24
    }
    sum := 0
    for i, v in n
        if (sum += v) >= cnt / 2
            return i - 1
    return 128
}
; During an ultimate there is a light blue name bar at the top, with blue lightning around it.
UltBar(bits, w, h) {
    y := Round(h * 0.11)
    while y < h * 0.14 {
        n := 0
        loop 12 {
            c := NumGet(bits + (y * w + Round(w * (0.35 + A_Index * 0.004))) * 4, "uint")
            n += (c & 0xFF) > 200 && ((c >> 8) & 0xFF) > 170 && (c & 0xFF) > ((c >> 16) & 0xFF) + 40
        }
        if n >= 11
            return true
        y += 2
    }
    return false
}
; Looks for the lake in a picture of the whole window. {score, x}: score is about how much
; of it is seen (0.1% of the view = 1), x is where its middle is (0 = left, 1 = right).
ScanLake(bits, w, h, plain := false, ahead := false) {
    global sceneLight
    st := Max(3, Round(h / 135)), col := [], colY := [], total := 0, light := GroundLight(bits, w, h)
    low := Max(49, 0.62 * Min(160, light)), tint := plain ? 0 : LightTint(bits, w, h)
    if light > 125 && tint < 3                  ; only the dark is blue
        tint := 0
    else if light <= 125 && tint > 3            ; shaded snow gets rather blue then
        tint := 3 + (tint - 3) * 0.9
    ; in the dark: signs and the character's blue scarf are 0.25 - 0.34, the lake 0.36 - 0.45
    ; Dark = none of the last few views was light (one view alone can be all cliff, or all character)
    if !plain
        sceneLight := Max(light, sceneLight * 0.93)
    high := plain || sceneLight > 100 ? 255 : Max(60, 1.7 * sceneLight)    ; at night the water is dark; the scarf and the swirl are not
    minBlue := plain ? 0 : 0.305 * Min(1, Max(0, (130 - sceneLight) / 14))
    bar := UltBar(bits, w, h), p2 := Max(1, w // 960) * 4, p3 := w // 320 * 4, p4 := w // 192 * 4
    cap := light > 125 ? 256 : light * (tint > 0.3 ? 2.1 : 2.6)
    if tint > 2
        cap := Max(120, cap)
    loop 40
        col.Push(0), colY.Push(0)
    ; Far off, the lake has its snowy bank behind it. Hazy cliffs are as blue, but go on up to the top.
    bank := [], bright := Max(75, light * 1.12)
    loop w // st + 2
        bank.Push(false)
    y := Round(h * 0.01), yEnd := h * 0.88
    while y < yEnd {
        x := y < h * 0.055 ? Round(w * 0.42) : y < h * 0.14 ? Round(w * 0.26) : 0   ; skips the menu and the status line
        mid := y > h * 0.42 && y < h * 0.66             ; skips the character and its glow
        row := bits + y * w * 4
        while x < w - w // 192 - 1 {
            if mid && x > w * 0.455 && x < w * 0.545 {
                x += st
                continue
            }
            if bar && y < h * 0.17 && x > w * 0.32 && x < w * 0.72 {
                x += st
                continue
            }
            if y < h * 0.22 {
                c := NumGet(row + x * 4, "uint"), mx := Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
                if mx >= bright && mx - Min((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) < 0.25 * mx
                    bank[x // st + 1] := true
                if !bank[x // st + 1] {
                    x += st, total += 1
                    continue
                }
            }
            ; water is one even blue, the cliffs are speckled: so a few pixels in a row
            if NumGet(row + x * 4, "uchar") <= high && LakePix(NumGet(row + x * 4, "uint"), low, tint, minBlue) && LakePix(NumGet(row + x * 4 + p2, "uint"), low, tint, minBlue)
                && LakePix(NumGet(row + x * 4 + p3, "uint"), low, tint, minBlue) && LakePix(NumGet(row + x * 4 + p4, "uint"), low, tint, minBlue) && !Glow(bits, w, h, x, y, cap)
                i := x * 40 // w + 1, col[i] += 1, colY[i] += y
            x += st, total += 1
        }
        y += st
    }
    best := 0, bx := 0.5, by := 0.5, sum := 0, mx := 0, my := 0, gap := 0, top := 0, c0 := 0, c1 := 0, wide := 0
    loop 41 {
        v := A_Index <= 40 ? col[A_Index] : 0
        if v >= 2
            c0 := sum ? c0 : A_Index, c1 := A_Index, sum += v, mx += v * (A_Index - 0.5), my += colY[A_Index], gap := 0
        else if ++gap > 6 || A_Index = 41 {
            if sum {
                px := mx / sum / 40, py := my / sum / h, wd := RealWidth((c1 - c0 + 1) / 40, py, w / h)
                worth := plain || InPlace(px, py) ? sum * (ahead && Abs(GroundSpot(px, py).deg) < 30 ? 4 : 1) : 0
                if worth > top
                    top := worth, best := sum, bx := px, by := py, wide := wd
            }
            sum := 0, mx := 0, my := 0
        }
    }
    return {score: best * 1000 / Max(1, total), x: bx, y: by, wide: wide}
}
; How wide something on the ground really is (1 = camera distance), from the part of the view it takes up.
RealWidth(part, y, shape) {
    p := lookDown / 57.2958, up := (y - 0.5) / 0.714, a := p + ATan(up)
    return part * shape / 0.714 * Min(8, Sin(p) / Sin(Max(0.03, a)) * Cos(ATan(up)))
}
; near = "is the lake right here?": then it may fill the view, so there is no ground to compare
; with, and the plain look counts too.
FindLake(near := false, ahead := false) {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h)
    r := ScanLake(s.bits, s.w, s.h, false, ahead)
    if near && (p := ScanLake(s.bits, s.w, s.h, true)).score > r.score
        r := p
    Free(s)
    return r
}
; The words next to a prompt's key icon. Snow piles show the same kind of prompt.
PromptText(bits, w, h, cx, cy) {
    x0 := cx + 30, y0 := cy - 30, tw := Min(130, w - x0), th := Min(62, h - y0), z := 3, pad := 24
    if y0 < 0 || tw < 40 || th < 40
        return ""
    W2 := tw * z + pad * 2, H2 := th * z + pad * 2, img := Buffer(W2 * H2 * 4, 0xFF)
    loop th * z {
        y := A_Index - 1
        loop tw * z {
            x := A_Index - 1
            fx := x / z, xa := Integer(fx), xb := Min(tw - 1, xa + 1), tx := fx - xa
            fy := y / z, ya := Integer(fy), yb := Min(th - 1, ya + 1), ty := fy - ya
            v := (Lum(bits, w, x0 + xa, y0 + ya) * (1 - tx) + Lum(bits, w, x0 + xb, y0 + ya) * tx) * (1 - ty)
               + (Lum(bits, w, x0 + xa, y0 + yb) * (1 - tx) + Lum(bits, w, x0 + xb, y0 + yb) * tx) * ty
            q := 255 - Min(255, Max(0, Round((v - 40) * 1.4)))
            NumPut("uint", 0xFF000000 | q << 16 | q << 8 | q, img, ((y + pad) * W2 + x + pad) * 4)
        }
    }
    return Trim(RegExReplace(OcrText(img, W2, H2), "\s+", " "))
}
; Is this the lake's prompt? When the words can't be read, it goes by how much lake is around.
IsFishPrompt(p, unsure := 45) {
    WinGetClientPos , , &w, &h, WIN
    loop 3 {
        s := Snap(0, 0, w, h), text := ""
        try
            text := PromptText(s.bits, s.w, s.h, p.x, p.y)
        k := ScanLake(s.bits, s.w, s.h)
        Free(s)
        if text != "" || !CanWalk()
            break
        Send "{w up}"                       ; it may still have been fading in: stop and read again
        Sleep 200
        if !(q := FindPrompt())
            break
        p := q
    }
    ok := RegExMatch(text, "i)fish|lake|cast") || !RegExMatch(text, "i)pick|snow|ball| up") && k.score >= (text = "" ? 12 : unsure)
    if !ok
        Log_("another prompt, not the lake: '" text "' (lake " Round(k.score, 1) ")")
    return ok
}
CanWalk() => running && WinActive(WIN) && !thrown && !HopDue()

; Right mouse button drag: turns or tilts the camera.
DragView(dx, dy, dy2 := 0) {
    WinGetClientPos , , &w, &h, WIN
    MouseMove Round(w * 0.3), Round(h * 0.7), 0       ; not the middle: a prompt there blocks the mouse
    Sleep 40
    Click "Right Down"
    Sleep 60
    MoveBy(dx, dy)
    if dy2 {
        Sleep 40
        MoveBy(0, dy2)
    }
    Sleep 40
    Click "Right Up"
    Sleep 60
}
; With "enhance pointer precision" on, Windows makes faster moves count for more: always small
; steps at the same pace then. Without it big ones do the same in a quarter of the time.
MoveBy(dx, dy) {
    n := MouseStep(), left := Round(Max(Abs(dx), Abs(dy)))
    while left > 0
        k := Min(n, left), left -= k, MoveView(k * ((dx > 0) - (dx < 0)), k * ((dy > 0) - (dy < 0)))
}
MouseStep() {
    static n := 0
    if !n {
        m := Buffer(12, 0), DllCall("SystemParametersInfoW", "uint", 3, "uint", 0, "ptr", m, "uint", 0)
        n := NumGet(m, 8, "int") ? 15 : 60
    }
    return n
}
MoveView(dx, dy) {
    DllCall("mouse_event", "uint", 1, "int", dx, "int", dy, "uint", 0, "uptr", 0)
    static freq := 0
    if !freq
        DllCall("QueryPerformanceFrequency", "int64*", &freq)
    DllCall("QueryPerformanceCounter", "int64*", &now := 0)
    end := now + freq * 0.018           ; one picture of the game. Sleep would take twice as long
    while now < end
        DllCall("QueryPerformanceCounter", "int64*", &now)
}
; Tilts the camera to look down by this many degrees (80 = straight down, the most it can).
; How far a mouse move tilts depends on the player's sensitivity, so that is measured once.
TiltView(down) {
    global tiltPx, lookDown := down
    DragView(60, 0)                 ; the game can ignore the first drag after a key press
    px := tiltPx || (tiltPx := MeasureMouse()) || 3.4
    global heading += 60 / (px * 0.77)
    DragView(0, Round(px * 175), -Round(px * (80 - down)))
}
; How many mouse steps turn the camera by one degree: drags it all the way around until the
; first view is back. That depends on the player's sensitivity. 0 if it didn't work.
; Up and down is 0.77 times as fast.
MeasureMouse() {
    global turnPx
    DragView(0, 1200)
    DragView(0, -90)
    old := ToNum(IniRead(INI, "camera", "stepsPerDegree", 0), 0)
    if old > 0.2 && old < 20 {              ; measured before: still right if one turn ends where it began
        Sleep 150
        start := ViewPrint(), turnPx := old
        Turn(360)
        Sleep 150
        if (d := ViewDiff(start, ViewPrint())) < 0.5 {
            Log_("camera: " Round(old, 2) " mouse steps per degree, as before (match " Round(1 - d, 2) ")")
            return old / 0.77
        }
    }
    loop 2 {
        if !CanWalk()
            return 0
        Sleep 150
        start := ViewPrint(), low := 1, at := 0, n := 0, away := 0
        HoldRight()
        while n < 6500 {
            MoveView(15, 0), n += 15
            Sleep 15
            d := ViewDiff(start, ViewPrint())
            if d > 0.5
                away += 1                   ; it has turned away from the first view
            if away > 4 && d < low
                low := d, at := n
            if low < 0.55 && n > at * 1.03 + 30
                break
            if n > 300 && !away || !CanWalk()
                break                       ; it doesn't turn
        }
        if low < 0.55                       ; just past it: back in small steps for the exact spot
            loop 20 {
                MoveView(-5, 0), n -= 5
                Sleep 25
                d := ViewDiff(start, ViewPrint())
                if d < low
                    low := d, at := n
                if n < at - 15
                    break
            }
        ; In a corner the view after half a turn can look much like the first one. So if it isn't
        ; clear, on for as much again: after a half turn that fits a lot better.
        if low < 0.55 && low > 0.2 {
            low2 := 1, at2 := 0
            while n < at * 2 + 40 && CanWalk() {
                step := n < at * 2 - 45 ? 15 : 5
                MoveView(step, 0), n += step
                if step = 5 {
                    Sleep 25
                    d := ViewDiff(start, ViewPrint())
                    if d < low2
                        low2 := d, at2 := n
                }
            }
            if low2 < low - 0.1
                Log_("camera: that was only half a turn (" Round(1 - low, 2) ", now " Round(1 - low2, 2) ")"), low := low2, at := at2
        }
        DropRight()
        if low < 0.45
            break
    }
    turnPx := low < 0.45 ? at / 360 : 0
    if low < 0.32
        try DirCreate(DATADIR), IniWrite(Round(turnPx, 4), INI, "camera", "stepsPerDegree")
    if !turnPx && old > 0.2 && old < 20     ; right at the big tree nothing looks the same twice
        turnPx := old
    Log_("camera: " Round(turnPx, 2) " mouse steps per degree (match " Round(1 - low, 2) ")")
    return turnPx / 0.77
}
HoldRight() {
    WinGetClientPos , , &w, &h, WIN
    MouseMove Round(w * 0.3), Round(h * 0.7), 0       ; not the middle: a prompt there blocks the mouse
    Sleep 40
    Click "Right Down"
    Sleep 60
}
DropRight() {
    Sleep 40
    Click "Right Up"
    Sleep 40
}
; Turns the camera to the right (or left when below 0). With the mouse: the speed of the arrow
; keys changes with how busy the computer is, a mouse step always turns by the same amount.
Turn(deg) {
    global heading
    if turnPx {
        left := Round(Abs(deg) * turnPx), dir := deg > 0 ? 1 : -1
        if !left
            return
        HoldRight()
        while left > 0
            n := Min(MouseStep(), left), left -= n, MoveView(n * dir, 0), heading := Mod(heading + dir * n / turnPx, 360)
        DropRight()
        return
    }
    key := deg > 0 ? "Right" : "Left"
    Send "{" key " down}"
    Sleep Max(1, Abs(deg) / TURN_SPEED * 1000 - 27)      ; 27 ms go by around it
    Send "{" key " up}"
    heading := Mod(heading + deg, 360)
}
; Where a spot on the ground is, seen from the character: {deg: how far to turn to face it,
; dist: how far away, 1 = the distance of the camera}. The camera looks down at the
; character by LOOK_DOWN degrees and shows 70 degrees from top to bottom.
GroundSpot(x, y) => GroundSpotAt(x, y, lookDown)
GroundSpotAt(x, y, tilt) {
    WinGetClientPos , , &w, &h, WIN
    p := tilt / 57.2958, u := (x - 0.5) * 1.4004 * w / h, v := (0.5 - y) * 1.4004
    down := Max(0.05, Sin(p) - v * Cos(p)), t := Sin(p) / down
    side := u * t, ahead := (Cos(p) + v * Sin(p)) * t - Cos(p)
    deg := DllCall("msvcrt\atan2", "double", side, "double", ahead, "cdecl double") * 57.2958
    return {deg: deg, dist: Sqrt(side ** 2 + ahead ** 2)}
}

; The two things that show the way when the lake is hidden: the race gate (a bright white
; doorway under a red banner, next to the lake) and the big tree (lots of green, by the square).
; {gate: {n, x, y}, tree: {n, x, y}}: n = how much of it is seen (0.1% of the view = 1).
FindMarks(bits, w, h) {
    st := Max(3, h // 200), total := 0, bar := UltBar(bits, w, h)
    gc := [], gy := [], gl := [], rc := [], ry := [], tc := [], ty := [], tl := []
    loop 40
        gc.Push(0), gy.Push(0), gl.Push(0), rc.Push(0), ry.Push(0), tc.Push(0), ty.Push(0), tl.Push(0)
    y := Round(h * 0.01), yEnd := h * 0.88
    while y < yEnd {
        x := y < h * 0.055 ? Round(w * 0.42) : y < h * 0.14 ? Round(w * 0.26) : 0, row := bits + y * w * 4
        while x < w - 12 {
            c := NumGet(row + x * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
            i := x * 40 // w + 1, total += 1
            if bar && y > h * 0.06 && y < h * 0.17 && x > w * 0.32 && x < w * 0.68 && b > 150 {
                x += st
                continue
            }
            if b >= 232 && g >= 205 && r >= 180 && b > r + 3 && g > r {
                c := NumGet(row + (x + 10) * 4, "uint")
                if (c & 0xFF) >= 232 && ((c >> 8) & 0xFF) >= 205 && (c & 0xFF) > ((c >> 16) & 0xFF) + 3
                    gc[i] += 1, gy[i] += y, gl[i] := y
            } else if r >= 70 && g < r * 0.42 && b < r * 0.47
                rc[i] += 1, ry[i] += y
            else if g >= 28 && g > r * 1.45 && g > b * 1.45
                tc[i] += 1, ty[i] += y, tl[i] := y
            x += st
        }
        y += st
    }
    tree := MarkBlob(tc, ty, h, total), red := 0, redY := 0
    ; its foot tells where it stands: the middle is high up in the air
    low := 0, fx := 0, fn := 0
    loop tree.c1 - tree.c0 + 1
        i := tree.c0 + A_Index - 1, low := tc[i] >= 4 ? Max(low, tl[i]) : low
    loop tree.c1 - tree.c0 + 1
        if tc[i := tree.c0 + A_Index - 1] >= 4 && tl[i] > low - h * 0.035
            fx += i - 0.5, fn += 1
    tree.footY := low / h, tree.footX := fn ? fx / fn / 40 : 0.5
    ; The big tree has white lights and red bands of its own: the gate only counts beside it
    if tree.n > 10
        loop 40 {
            i := A_Index
            loop 7
                if (j := i + A_Index - 4) >= 1 && j <= 40 && tc[j] >= 6 {
                    gc[i] := 0, rc[i] := 0
                    break
                }
        }
    gate := MarkBlob(gc, gy, h, total)
    gate.low := gate.y
    loop 40 {
        if Abs((A_Index - 0.5) / 40 - gate.x) < 0.1
            red += rc[A_Index], redY += ry[A_Index]
        if Abs((A_Index - 0.5) / 40 - gate.x) < 0.04 && gc[A_Index] >= 2
            gate.low := Max(gate.low, gl[A_Index] / h)
    }
    if gate.n < (tree.n > 40 ? 0.5 : 1.2)      ; from the tree it is far off, half behind the menu
        gate.n := 0
    else if red * 1000 / total >= Max(0.4, gate.n * 0.05) && redY / red / h < gate.y
        gate.banner := true         ; the red banner is there: that is it
    else if tree.n > 10 && (tree.n > 60 || Abs(tree.x - gate.x) < 0.3)
        gate.n := gate.y < 0.17 && gate.n >= (tree.n > 40 ? 0.5 : 1.5) ? gate.n : 0      ; so near the big tree only if far off or with the banner
    else if gate.y < 0.17
        gate.n := gate.n < 2 || gate.x > 0.3 && gate.x < 0.7 && gate.n < 5 ? 0 : gate.n    ; the banner is above the view
    else if red * 1000 / total < 0.6 || red * 1000 / total < gate.n * 0.08
        gate.n := 0                 ; no banner: something else that is white
    if tree.n < 2 || tree.y > 0.35 && tree.n < 10
        tree.n := 0                 ; presents and wreaths are green too
    return {gate: gate, tree: tree}
}
MarkBlob(col, colY, h, total) {
    best := {n: 0, x: 0.5, y: 0.5, c0: 1, c1: 0}, sum := 0, mx := 0, my := 0, gap := 0, c0 := 0, c1 := 0
    loop 41 {
        v := A_Index <= 40 ? col[A_Index] : 0
        if v >= 2
            c0 := sum ? c0 : A_Index, c1 := A_Index, sum += v, mx += v * (A_Index - 0.5), my += colY[A_Index], gap := 0
        else if ++gap > 2 || A_Index = 41 {
            if sum * 1000 / total > best.n
                best := {n: sum * 1000 / total, x: mx / sum / 40, y: my / sum / h, c0: c0, c1: c1}
            sum := 0, mx := 0, my := 0
        }
    }
    return best
}
; From the last look around: the way to the race gate, or else to the tree. 0 if neither was seen,
; or it is so near that the lake would be in view from here.
MarkWay() {
    way := 0, top := 0
    for i, v in views {
        for name in ["gate", "tree"] {
            k := v.marks.%name%
            if name = "gate" && k.n && GroundSpot(k.x, k.low).dist < GATE_KEEP + 0.5
                continue                    ; near enough: never right up to the gate
            if !k.n || k.n > (name = "gate" ? 12 : 40) || name = "tree" && treeDone
                continue
            worth := k.n + (name = "gate" ? 1000 : 0)
            if worth > top {
                top := worth, way := {name: name, turn: Round(Norm(v.at - heading + GroundSpot(k.x, k.y).deg)), n: k.n, dist: GroundSpot(k.x, name = "gate" ? k.low : k.y).dist}
            }
        }
    }
    return way
}
; Looks for the lake. If it is nowhere: next to a cliff the camera gets pushed in close and sees
; little, so walk to the open side first; elsewhere tilt the camera to see further away.
SeekLake() {
    global atLake, lakeSeen, blindMs, lakeDist, roams, treeDone, sights := [], seekDist := 0
    if roams {                          ; a hit or a cutscene can have moved the camera since
        ZoomOut()
        TiltView(lookDown)
    }
    loop 2 {
        if FaceLake(lookDown = LOOK_DOWN)
            return true
        if !CanWalk() || roams >= 8
            return false
        if !(go := Locate()) && place && A_TickCount - place.t < 40000
            go := LakeSpot()                ; nothing to go by from here: by the steps since then
        if go && (go.dist > 0.5 || ++atLake <= 2) {
            roams += 1, lakeSeen := 4, blindMs := Max(1500, Min(9000, (go.dist - 0.5) / WALK_SPEED * 1000)), lakeDist := 9
            Log_("going there: " Round(go.deg) " deg"), seekDist := go.dist
            Aim(go.deg, go.dist, "To the lake, from memory", 0xFFD040, SafeWay(go.deg, go.dist))
            Turn(SafeWay(go.deg, go.dist))
            Sleep 200
            return true
        }
        if A_Index = 1 && lookDown = LOOK_DOWN {        ; tilted up a bit it sees much further
            TiltView(LOOK_FAR)
            continue
        }
        way := MarkWay(), beside := ""
        if way && way.name = "tree" && way.n > 12       ; it is there already, and next to the tree nothing else is in view
            treeDone := true, beside := way.turn, way := 0
        if way {
            roams += 1, lakeSeen := 4, blindMs := 5000, lakeDist := 9
            if way.name = "gate"            ; the lake is next to it, so stop well before it and look again
                blindMs := Min(5000, (way.dist - GATE_KEEP - 0.25) / WALK_SPEED * 1000)
            if way.name = "tree" && way.n > 5
                treeDone := true            ; from there on, away from the cliffs leads to the square
            Log_("no lake in sight, walking to the " way.name " (" way.turn " deg, size " Round(way.n, 1) ")")
            Aim(way.turn, 1.5, way.name = "gate" ? "Can't see the lake: towards the gate" : "Can't see the lake: to the big tree", 0xFF9030, SafeWay(way.turn))
            Turn(SafeWay(way.turn))
            Sleep 200
            return true
        }
        open := OpenSide()
        if beside != "" && Abs(off := Norm(open.turn - beside)) < 70       ; not through the tree
            open.turn := Round(Norm(beside + (off < 20 ? -70 : 70)))      ; no clear side: left, there the lake is from the spawn point at the tree
        if open.wall > 0.6 || A_Index = 2 || lookDown = LOOK_FAR {
            roams += 1, lakeSeen := 4, blindMs := open.wall > 0.4 ? 6000 : 3500, lakeDist := 9     ; right out of a corner
            Log_("no lake in sight, walking to the open side (" open.turn " deg, wall " Round(open.wall, 2) ")")
            Aim(open.turn, 1, "Can't see the lake: out into the open", 0xFF9030, SafeWay(open.turn, 0.6))
            Turn(SafeWay(open.turn, 0.6))
            Sleep 200
            return true
        }
        if lookDown = LOOK_DOWN
            TiltView(LOOK_FAR)
    }
}
; From the pictures of the last look around: which way has the least dark cliff in view, and
; how much of the worst view is cliff.
OpenSide() {
    ref := ViewLight(), worst := 0, sx := 0, sy := 0
    for i, v in views {
        n := CliffShare(v, ref), a := v.at / 57.2958
        worst := Max(worst, n), sx += n * Cos(a), sy += n * Sin(a)
    }
    deg := DllCall("msvcrt\atan2", "double", -sy, "double", -sx, "cdecl double") * 57.2958
    return {turn: Round(Norm(deg - heading)), wall: worst}
}
ViewLight() {
    ref := 0
    for v in views
        ref := Max(ref, v.light)
    return ref
}
CliffShare(v, ref) {
    n := 0
    loop Round(ref * 0.4 / 8)
        n += v.bins[A_Index]
    return n
}
; How light the view is, and how much of it falls in each of 32 steps from dark to light.
LightView() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h), b := [], cnt := 0, y := Round(h * 0.1)
    loop 32
        b.Push(0)
    while y < h * 0.86 {
        x := 0
        while x < w {
            c := NumGet(s.bits + (y * w + x) * 4, "uint")
            b[Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) // 8 + 1] += 1, x += 24, cnt += 1
        }
        y += 24
    }
    light := GroundLight(s.bits, w, h), marks := FindMarks(s.bits, w, h)
    marks.far := FarMarks(s.bits, w, h, lookDown)
    Free(s)
    SeeGate(marks.gate)
    loop 32
        b[A_Index] /= cnt
    return {light: light, bins: b, marks: marks}
}
; How many ice sheets are in view. Only the lake has them.
IceSheets() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h), n := ScanIce(s.bits, w, h).Length
    Free(s)
    return n
}
; Turns around until the lake is in view. False if a full turn didn't show it.
FaceLake(first := false) {
    global lakeSeen, blindMs, lakeDist, views := [], seekDist
    best := {score: 0, x: 0.5, y: 0.5, at: 0}, fresh := !place, fooled := false
    AimNote("Looking around for the lake")
    if CloseWheel()                     ; the camera did not follow while it was open
        ZoomOut(), TiltView(lookDown)
    loop TURNS_ALL {
        if !CanWalk()
            return false
        Sleep 120
        k := FindLake(), views.Push(LightView()), views[views.Length].at := heading, views[views.Length].tilt := lookDown, views[views.Length].lake := k, sights.Push(views[views.Length])
        if lakeNear && k.score >= 5 && GroundSpot(k.x, k.y).dist < 1.5 {
            best := {score: k.score, x: k.x, y: k.y, at: A_Index}       ; just knocked away: that must be it
            break
        }
        if k.score >= 5 && k.score < 30 && k.y > 0.5 && GroundSpot(k.x, k.y).dist < 0.8 && IceSheets() < 3 {      ; the scarf hangs below the middle
            Turn(180)
            Sleep 200
            back := FindLake().score
            Turn(180)
            if back < 4 {
                Log_("not the lake: score " Round(k.score, 1) " right here, but " Round(back, 1) " from the other side")
                k.score := 0, fooled := true
            }
        }
        if k.score > best.score
            best := {score: k.score, x: k.x, y: k.y, at: A_Index}
        if k.score >= (place ? 8 : 25)
            break
        if A_Index < TURNS_ALL && KnowsPlace() && LakeSpot().dist > 0.8 {      ; so near, the lake itself has to be found
            Log_("knows where it is after " A_Index " views")
            break
        }
        Turn(360 / TURNS_ALL)               ; the view is about 100 degrees wide
    }
    global lakeNear := false            ; only for the first look
    Log_("lake search: score " Round(best.score, 1) " at x " Round(best.x, 2) ", view " best.at)
    ; Below 3 it can be icicles and the like, but also the lake far off. Good enough for the
    ; direction, unless there is mostly cliff that way.
    if best.score < 3 && LeaveRace()
        return FaceLake(first)
    if fresh && (place || Locate()) {                 ; now that it knows the place: which of that can be the lake?
        best := {score: 0, x: 0.5, y: 0.5, at: 0}
        for i, v in views
            if v.lake.score > best.score && InPlace(v.lake.x, v.lake.y, v.at)
                best := {score: v.lake.score, x: v.lake.x, y: v.lake.y, at: i}
    }
    ; Against a cliff the camera is pushed right up to the character, and its own blue scarf fills
    ; the view. Then nothing close by counts: first out into the open.
    if fooled && !place && best.score && GroundSpot(best.x, best.y).dist < 0.8 && OpenSide().wall > 0.55 {
        Log_("that is its own scarf, in front of a cliff")
        return false
    }
    if best.score < 3 && place && LakeSpot().dist > 0.8
        return false                        ; knowing the place is better than a speck of blue
    if !place && first && best.score < 25 {
        Log_("not sure about that yet, looking further")
        return false                        ; there is a blue swirl in the square, and scarves
    }
    if best.score < 3 && (best.score < 1 || GroundSpot(best.x, best.y).dist < 1 || CliffShare(views[best.at], ViewLight()) > 0.5)
        return false
    if Abs(back := Norm(views[best.at].at - heading)) > 2
        Turn(back), Sleep(150)
    lakeSeen := Min(best.score, 12), g := GroundSpot(best.x, best.y), lakeDist := g.dist, seekDist := g.dist
    Log_("the lake is " Round(g.dist, 1) " away, turning " Round(g.deg))
    if best.score < 3
        lakeSeen := 3
    Aim(g.deg, g.dist, "To the lake", 0x40E070, SafeWay(g.deg, g.dist))
    blindMs := best.score < 3 ? 2500 : best.score >= 4 ? Min(4500, Max(1500, 2000 * g.dist)) : 1500
    Turn(SafeWay(g.deg, g.dist))
    Sleep 200
    return true
}
; A small picture of the view, to notice when walking changes nothing (stuck).
ViewPrint() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, Round(h * 0.45), w, Round(h * 0.4)), out := []
    loop 6 {
        y := Integer((A_Index - 0.5) * s.h / 6)
        loop 24 {
            x := Integer((A_Index - 0.5) * s.w / 24)
            if x > s.w * 0.4 && x < s.w * 0.6
                continue
            out.Push((NumGet(s.bits + (y * s.w + x) * 4, "uint") >> 8) & 0xFF)
        }
    }
    Free(s)
    return out
}
ViewDiff(a, b) {
    d := 0
    for i, v in a
        d += Abs(v - b[i]) > 6
    return d / a.Length
}
; Steps aside to get past something big, then faces the lake again. Each time further, on the other side.
WalkAround(n) {
    aside := n & 1 ? 80 : -80, end := A_TickCount + Min(6000, 1500 + 1300 * n)
    Log_("no closer than before, walking around it to the " (n & 1 ? "right" : "left"))
    Aim(aside, 0.6, "Something is in the way: around it", 0xFF9030)
    from := heading, Turn(SafeWay(aside, 0.6))
    Send "{w down}"
    while CanWalk() && A_TickCount < end {
        LookForGate()
        if Abs(bend := SafeWay(0, 0.6)) > 5
            Turn(bend)
        Send "{Space}"
        Sleep 300
    }
    Send "{w up}"
    Turn(SafeWay(Norm(from - heading)))
    Sleep 150
}
; One walk to the lake, until the Fish prompt shows (true) or it gets thrown somewhere else.
WalkOnce(began, end) {
    global treeDone := false, north := "", place := 0, treeAt := 0, atLake := 0, lakeSeen, blindMs, lakeDist, roams := 0, nearN := 0, iceTry := 0, iceAt := 0, closest := 99, closerAt := A_TickCount
    if (p := FindPrompt()) && IsFishPrompt(p) {
        Log_("already at the Fish prompt")
        return true
    }
    Log_("walking back to the lake")
    Hud_("Walking back to the lake...")
    ReleaseAll()
    CloseWheel()
    StartTrack()
    ZoomOut()                           ; all the way out sees the most
    TiltView(LOOK_FAR)                  ; sees the gate, the tree and the lake from far off
    gateLook := 0
    ok := false, why := "time is up", lostAt := 0, stuck := 0, side := 1, skipUntil := 0, turns := 0, walking := false
    if !SeekLake()
        why := "the lake isn't in view"
    else {
        print := ViewPrint(), printAt := A_TickCount, soughtAt := A_TickCount, arounds := 0, noCloser := 0
        while CanWalk() && A_TickCount < end {
            if (p := FindPrompt()) && A_TickCount > skipUntil && !IsFishPrompt(p)
                skipUntil := A_TickCount + 700      ; a snow pile: walk on
            else if p && A_TickCount > skipUntil {
                Send "{w up}"
                if BackToPrompt() {
                    ok := true
                    break
                }
            }
            if A_TickCount > gateLook
                LookForGate(), gateLook := A_TickCount + 700
            k := FindLake(false, lakeSeen >= 5)
            if forgot {                     ; hit on the way, but the lake is in view
                Forget(), closest := 99, closerAt := soughtAt := A_TickCount, lostAt := 0, stuck := 0, gateLook := 0
                if k.score < 5 {            ; not any more
                    global thrown := true
                    break
                }
            }
            Hud_("Walking back to the lake...")
            if !walking
                print := ViewPrint(), printAt := A_TickCount
            else if A_TickCount - printAt > 900 {
                now := ViewPrint(), moved := ViewDiff(print, now), print := now, printAt := A_TickCount
                if moved > 0.12
                    stuck := 0
                else {
                    stuck += 1, Log_("stuck " stuck ", jumping (moved " Round(moved, 2) ")")
                    key := side > 0 ? "d" : "a", side := -side
                    if stuck > 1 && SideDash(key) {
                        printAt := A_TickCount
                        continue
                    }
                    Send "{Space down}{" key " down}"
                    Sleep 350 + 250 * Min(stuck, 4)
                    Send "{Space up}{" key " up}"
                }
            }
            walking := false
            g := GroundSpot(k.x, k.y)
            if k.score < Max(0.8, lakeSeen * 0.25) || g.dist < 0.55 && lakeDist > 1.3 {
                lostAt := lostAt || A_TickCount
                if A_TickCount - lostAt <= blindMs {
                    if Abs(bend := SafeWay(0)) > 5 {        ; the race gate is that way
                        Send "{w up}"
                        Turn(bend)
                    }
                    Send("{w down}"), walking := true       ; still the way it was seen last
                    if lakeDist = 9 && place && Abs((m := LakeSpot()).deg) < 12 && FrontDash(m.dist - 0.4)      ; going there from memory
                        printAt := A_TickCount + 600
                } else {
                    Send "{w up}"
                    before := seekDist, went := (A_TickCount - soughtAt) / 1000 * WALK_SPEED, was := place
                    if !SeekLake() {
                        why := "lost sight of the lake"
                        break
                    }
                    ; Hardly any closer than at the last look: something big is in the way, like the
                    ; cabin. The camera swings about at a wall, so that doesn't look like being stuck.
                    ; With its place known both times that tells it. Otherwise the distance has to: that also
                    ; grows when it only now sees where it really is.
                    if was && place && was.t != place.t && was.err < 1.3 && place.err < 1.3
                        blocked := went > 0.5 && Sqrt((place.x - was.x) ** 2 + (place.y - was.y) ** 2) < 0.25 * went
                    else
                        blocked := before && seekDist && before - seekDist < 0.4 * went && went - before + seekDist > 0.35 && went > 0.5
                    if blocked && (lakeSeen < 5 || ++noCloser >= 2)        ; the lake in view: straight on, the first time
                        WalkAround(++arounds)
                    soughtAt := A_TickCount
                    lostAt := 0, closest := 99, closerAt := A_TickCount
                }
                continue
            }
            lostAt := 0
            lakeDist := g.dist, lakeSeen := Max(lakeSeen, Min(8, k.score * 0.8))
            if k.score >= 8
                global lakeAt := A_TickCount
            if tracing
                Log_("  going: score " Round(k.score, 1) " x " Round(k.x, 2) " y " Round(k.y, 2) " deg " Round(g.deg) " dist " Round(g.dist, 2))
            if g.dist < closest - 0.08
                closest := g.dist, closerAt := A_TickCount
            else if A_TickCount - closerAt > (g.dist < 0.8 && IceSheets() >= 3 ? 15000 : 6000) && g.dist > 0.4 {     ; with ice around it is the lake: more time
                Log_("not getting any closer to that (" Round(g.dist, 1) " away), so it is not the lake")
                Send "{w up}"
                Turn(SafeWay(g.deg + (g.deg > 0 ? -180 : 180), 0.6))
                lakeSeen := 4, blindMs := 2500, lakeDist := 9, lostAt := 0, closest := 99, closerAt := A_TickCount + 2500
                end_ := A_TickCount + 2500
                Send "{w down}"
                while CanWalk() && A_TickCount < end_ {
                    Send "{Space}"
                    Sleep 300
                }
                Send "{w up}"
                if !SeekLake() {
                    why := "the lake isn't in view"
                    break
                }
                continue
            }
            ; close to the lake: from here on it goes for the nearest ice sheet
            if g.dist < 0.75 && k.score > 5 && A_TickCount > iceAt && FindIce().Length {
                Send "{w up}"
                if StandOnIce() {
                    ok := true
                    break
                }
                iceAt := A_TickCount + 6000, lostAt := 0, closest := 99, closerAt := A_TickCount
                continue
            }
            ; at the lake and still no prompt after a few tries: it is standing on the ice.
            ; Straight on to the shore then, where the prompt is
            nearN := g.dist < 0.45 && k.score > 5 ? nearN + 1 : Max(0, nearN - 1)
            if nearN >= 3 {
                Log_("on the ice, walking on to the shore")
                if iceTry                       ; nothing on the last way across: take another
                    Turn(iceTry & 1 ? 45 : -80)
                iceTry += 1, Aim(0, 0.6, "Across the ice to the shore", 0x50C8FF)
                Send "{w down}"
                until_ := A_TickCount + 5000, print := ViewPrint(), printAt := A_TickCount
                while CanWalk() && A_TickCount < until_ && !FindPrompt() {
                    Sleep 30
                    if A_TickCount - printAt < 700
                        continue
                    now := ViewPrint()
                    if ViewDiff(print, now) < 0.12 {    ; a rock or a snowman: jump and go around
                        key := side > 0 ? "d" : "a"
                        Send "{Space down}{" key " down}"
                        until2 := A_TickCount + 700
                        while A_TickCount < until2 && !FindPrompt()
                            Sleep 30
                        Send "{Space up}{" key " up}"
                        if ++stuck & 1
                            side := -side
                    }
                    print := ViewPrint(), printAt := A_TickCount
                }
                Send "{w up}"
                if A_TickCount < until_
                    BackToPrompt()
                skipUntil := 0, nearN := 0, closest := 99, closerAt := A_TickCount    ; that walk doesn't count as getting no closer
                continue
            }
            go := SafeWay(g.deg, g.dist)    ; around the race gate if that is in between
            Aim(g.deg, g.dist, "To the lake", 0x40E070, go)
            if Abs(go) > 35 {               ; well off to the side or behind: stop and face it
                Send "{w up}"
                Turn(go), turns += 1
                Sleep 200
                if turns < 6
                    continue
            } else
                turns := 0
            if g.dist < 0.35 {               ; at the lake: towards the water, the prompt comes at the shore
                if WalkUntilPrompt(300, skipUntil)
                    Sleep 60
                else
                    Sleep 120
                continue
            }
            Send("{w down}"), walking := true, blindMs := 1500
            if Abs(go) > 6
                Turn(go * 0.7), Sleep(50)
            else if FrontDash(g.dist)
                printAt := A_TickCount + 600     ; it stands still for a moment after a dash
        }
    }
    Send "{w up}{a up}{d up}{s up}{Space up}{Left up}{Right up}"
    if !ok && CanWalk()
        LeaveRace()
    if !running
        why := "paused"
    else if thrown
        why := "it is somewhere else now, starting over"
    Log_(ok ? "back at the lake after " Round((A_TickCount - began) / 1000) " s of walking" : "couldn't get back: " why)
    return ok
}

; ===================== standing on the ice =====================

; The Fish prompt only shows on the ice sheets, the boat and the dock, not on open water.
; Finds the ice sheets in a picture taken from high up: [{deg, dist, n, x, y}], nearest first.
; Ice is a lighter and stronger blue than the water, and always has water next to it.
ScanIce(bits, w, h) {
    global sceneLight
    st := Max(3, Round(h / 180)), light := GroundLight(bits, w, h), low := Max(30, 0.5 * Min(160, light))
    tint := LightTint(bits, w, h), gw := w // st, gh := Round(h * 0.88) // st, y0 := Round(h * 0.07) // st
    if light > 125 && tint < 3
        tint := 0
    ; the water's colour: the usual one of all the lake there is
    n := [], cnt := 0, sr := [], sb := []
    loop 256
        n.Push(0), sr.Push(0), sb.Push(0)
    gy := y0
    while gy < gh {
        row := bits + gy * st * w * 4, gx := 0
        while gx < gw {
            c := NumGet(row + gx * st * 4, "uint")
            if LakePix(c, low, tint) && LakePix(NumGet(row + (gx * st + 6) * 4, "uint"), low, tint)
                g := ((c >> 8) & 0xFF) + 1, n[g] += 1, sr[g] += (c >> 16) & 0xFF, sb[g] += c & 0xFF, cnt += 1
            gx++
        }
        gy++
    }
    if cnt < 60
        return []
    top := 0, wg := 0                   ; the commonest shade, over 7 steps of brightness
    loop 250 {
        k := A_Index + 3, sum := 0
        if k > 252
            break
        loop 7
            sum += n[k - 4 + A_Index]
        if sum > top
            top := sum, wg := k
    }
    cn := 0, r := 0, b := 0
    loop 7
        i := wg - 4 + A_Index, cn += n[i], r += sr[i], b += sb[i]
    wr := r / cn, wb := b / cn, wg -= 1, hue := (wg - wr) / wb
    ; mark every spot: 1 = water, 2 = ice
    grid := Buffer(gw * gh, 0), gy := y0
    while gy < gh {
        row := bits + gy * st * w * 4, gx := 0
        while gx < gw {
            c := NumGet(row + gx * st * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
            if g >= wg * 1.22 && b >= wb * 1.16 && b <= wb * 2.1 && b > g && (g - r) / b >= Max(0.13, hue + 0.025) && (b - r) / b >= 0.24
                NumPut("uchar", 2, grid, gy * gw + gx)
            else if Abs(g - wg) <= wg * 0.12 + 2 && Abs(b - wb) <= wb * 0.12 + 2 && Abs(r - wr) <= wr * 0.14 + 3
                NumPut("uchar", 1, grid, gy * gw + gx)
            gx++
        }
        gy++
    }
    out := []
    loop gw * gh {
        at := A_Index - 1
        if NumGet(grid, at, "uchar") != 2
            continue
        NumPut("uchar", 3, grid, at)
        stack := [at], cells := 0, sx := 0, sy := 0, wet := 0, x1 := gw, x2 := 0, y1 := gh, y2 := 0
        while stack.Length {
            q := stack.Pop(), x := Mod(q, gw), y := q // gw
            cells++, sx += x, sy += y, x1 := Min(x1, x), x2 := Max(x2, x), y1 := Min(y1, y), y2 := Max(y2, y)
            for d in [[1, 0], [-1, 0], [0, 1], [0, -1]] {
                nx := x + d[1], ny := y + d[2]
                if nx < 0 || ny < y0 || nx >= gw || ny >= gh
                    continue
                v := NumGet(grid, ny * gw + nx, "uchar")
                if v = 2
                    NumPut("uchar", 3, grid, ny * gw + nx), stack.Push(ny * gw + nx)
                else if v != 3 {
                    loop 3 {            ; the edge is a mix of both, so look a little further
                        mx := x + d[1] * (A_Index + 1), my := y + d[2] * (A_Index + 1)
                        if mx >= 0 && my >= y0 && mx < gw && my < gh && BigWater(grid, my * gw + mx, gw, gh) {
                            wet++
                            break
                        }
                    }
                }
            }
        }
        if cells < 10 || wet < 3 || wet < Sqrt(cells) * 0.6
            continue
        lit := 0, gy := y1              ; the blue swirl in the square has a very bright middle
        while gy <= y2 {
            gx := x1
            while gx <= x2 {
                c := NumGet(bits + (gy * w + gx) * st * 4, "uint"), b := c & 0xFF
                lit += b > wb * 2.2 && b > 1.35 * ((c >> 16) & 0xFF), gx++
            }
            gy++
        }
        if lit >= 3
            continue
        k := GroundSpot((sx / cells + 0.5) * st / w, (sy / cells + 0.5) * st / h)
        out.Push({deg: k.deg, dist: k.dist, n: cells, x: (sx / cells + 0.5) * st / w, y: (sy / cells + 0.5) * st / h})
    }
    loop out.Length - 1 {               ; nearest first; a tiny sheet counts as a bit further away
        i := A_Index + 1
        while i > 1 && out[i].dist + (out[i].n < 25 ? 0.12 : 0) < out[i - 1].dist + (out[i - 1].n < 25 ? 0.12 : 0)
            t := out[i], out[i] := out[i - 1], out[i - 1] := t, i--
    }
    return out
}
; Is this spot part of a big stretch of water? (4 = known to be, 5 = known not to be)
BigWater(grid, at, gw, gh) {
    v := NumGet(grid, at, "uchar")
    if v != 1
        return v = 4
    NumPut("uchar", 6, grid, at), all := [at], i := 0
    while ++i <= all.Length {
        q := all[i], x := Mod(q, gw)
        for d in [x < gw - 1 ? 1 : 0, x ? -1 : 0, gw, -gw]
            if d && q + d >= 0 && q + d < gw * gh && NumGet(grid, q + d, "uchar") = 1
                NumPut("uchar", 6, grid, q + d), all.Push(q + d)
    }
    v := all.Length >= 90 ? 4 : 5
    for q in all
        NumPut("uchar", v, grid, q)
    return v = 4
}
FindIce() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h), r := ScanIce(s.bits, s.w, s.h)
    Free(s)
    return r
}
; Walks onto the nearest ice sheet and stops there. True once it stands at a Fish prompt.
; If one sheet has no prompt it goes to the next.
WalkUntilPrompt(ms, skip := 0) {
    until_ := A_TickCount + ms, there := false
    Send "{w down}"
    while CanWalk() && A_TickCount < until_ && !there {
        Sleep 20
        there := A_TickCount > skip && FindPrompt(Mod(A_Index, 8) != 0)
    }
    Send "{w up}"
    if there
        BackToPrompt()
    return there
}
; The prompt only shows on a small spot, so it is often past it by the time it stops. Small
; steps back then, until the prompt shows again.
BackToPrompt() {
    Sleep 200
    loop 7 {
        if FindPrompt()
            return true
        if A_Index = 7 || !CanWalk()
            return false
        Send "{s down}"
        Sleep 50
        Send "{s up}"
        Sleep 250
    }
}
StandOnIce(ms := 14000) {
    end := A_TickCount + ms, side := 1, seen := 0, stuck := 0, told := false, wrong := 0, skip := 0
    Send "{w up}"
    while CanWalk() && A_TickCount < end {
        ; standing still with the Fish prompt showing is all it takes
        if A_TickCount > skip && FindPrompt() {
            Sleep 250
            back := 0
            while !FindPrompt() && back++ < 3 {     ; slid just past it
                Send "{s down}"
                Sleep 90
                Send "{s up}"
                Sleep 300
            }
            if (p := FindPrompt()) && IsFishPrompt(p) {
                Sleep 250
                if FindPrompt() {
                    Log_("standing at the prompt")
                    return true
                }
            } else if p {
                skip := A_TickCount + 1000              ; a snow pile: walk on
                if ++wrong >= 4 {
                    Log_("only a snow pile here")
                    return false
                }
            }
        }
        spots := FindIce()
        if !spots.Length {
            if ++seen > 3
                break
            Sleep 150
            continue
        }
        seen := 0, k := spots[1]
        if !told
            told := true, Log_("nearest ice: " Round(k.dist, 2) " away, " Round(k.deg) " deg (" spots.Length " sheets seen)")
        if k.dist < 0.07 {
            Send "{w up}"
            Sleep 350
            if A_TickCount > skip && FindPrompt()
                continue
            if spots.Length < 2
                break
            k := spots[2]               ; nothing here: straight to the next one
            Log_("no prompt on this ice, trying the next (" Round(k.dist, 2) " away)")
            Turn(SafeWay(k.deg, k.dist))
            Sleep 120
            WalkUntilPrompt(Min(3000, k.dist / WALK_SPEED * 1000), skip)
            Sleep 150
            continue
        }
        if tracing
            Log_("  ice: " Round(k.dist, 2) " away, " Round(k.deg) " deg, size " k.n)
        LookForGate()
        go := SafeWay(k.deg, k.dist)
        Aim(k.deg, k.dist, "Onto the ice", 0x50C8FF, go)
        if Abs(go) > 8 {
            Turn(go)
            Sleep 120
        }
        print := ViewPrint()
        if WalkUntilPrompt(Max(60, Min(900, (k.dist - 0.03) / WALK_SPEED * 1000)), skip)
            continue
        Sleep 120
        if ViewDiff(print, ViewPrint()) < 0.05 && k.dist > 0.12 {
            key := side > 0 ? "d" : "a", side := -side      ; a rock or the edge: jump over it
            Send "{w down}{Space down}"
            Sleep 200
            Send "{Space up}{" key " down}"
            Sleep 250 + 150 * Min(++stuck, 4)
            Send "{" key " up}{w up}"
        }
    }
    Send "{w up}"
    return (p := FindPrompt()) && IsFishPrompt(p)
}

; ===================== keeping away from the race gate =====================

; Walking into the race gate puts you in a race. So whenever the gate is seen its place is
; remembered, and no walk may come closer to it than GATE_KEEP. To know where it is while it
; is out of view, this follows every turn and step (dead reckoning).
StartTrack() {
    global posX := 0, posY := 0, gateAt := 0, trackAt := A_TickCount
    SetTimer Track, 40
    LayerOn()
}
StopTrack() => (SetTimer(Track, 0), LayerOff())
Track() {
    global posX, posY, trackAt
    WatchWalk()
    now := A_TickCount, far := (now - trackAt) / 1000 * WALK_SPEED, trackAt := now
    f := GetKeyState("w") - GetKeyState("s"), r := GetKeyState("d") - GetKeyState("a")
    if !f && !r
        return
    n := far / Sqrt(f * f + r * r), a := heading / 57.2958
    posX += n * (f * Sin(a) + r * Cos(a)), posY += n * (f * Cos(a) - r * Sin(a))
    if f > 0 && (g := GateSpot()) && g.dist < KeepAway() * 0.85 && Abs(g.deg) < 85
        Send "{w up}"                   ; the last line of defence: no further that way
}
; How far to stay away: more when it hasn't been seen for a while, as its place gets less certain.
KeepAway() => GATE_KEEP + Min(0.2, (A_TickCount - gateAt.t) / 1000 * 0.04)
; Where the gate is from here: {deg, dist}, or 0 if it hasn't been seen.
GateSpot() {
    if !gateAt
        return 0
    x := gateAt.x - posX, y := gateAt.y - posY
    return {deg: Norm(DllCall("msvcrt\atan2", "double", x, "double", y, "cdecl double") * 57.2958 - heading), dist: Sqrt(x * x + y * y)}
}
Norm(deg) {
    deg := Mod(Mod(deg, 360) + 360, 360)
    return deg > 180 ? deg - 360 : deg
}
; Remembers the gate when a picture shows it.
SeeGate(gate) {
    global gateAt
    if !gate.n || gate.y > 0.6          ; it stands against the cliff, so it is never this side of the character
        return
    k := GroundSpot(gate.x, gate.low), old := GateSpot()
    if k.dist > 4
        return
    ; its foot can be hidden behind a tree, which makes it look further away than it is
    if old && A_TickCount - gateAt.t < 8000 && Abs(Norm(k.deg - old.deg)) < 25 && k.dist > old.dist + 0.25
        return
    if !old
        Log_("race gate seen " Round(k.dist, 1) " away, keeping clear of it")
    a := (heading + k.deg) / 57.2958
    gateAt := {x: posX + k.dist * Sin(a), y: posY + k.dist * Cos(a), t: A_TickCount}
}
LookForGate() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h), m := FindMarks(s.bits, w, h)
    Free(s)
    SeeGate(m.gate)
}
; The way to go (how far to turn) for somewhere deg to the side and dist away, going around
; the gate if it is in between.
SafeWay(deg, dist := 0.35) {
    static side := 1, sideAt := 0
    if !(g := GateSpot())
        return deg
    keep := KeepAway()
    off := Norm(deg - g.deg)
    if Abs(off) > 12 || A_TickCount - sideAt > 4000
        side := off < 0 ? -1 : 1
    if g.dist < keep {             ; too close already: out first
        if Abs(off) >= 100
            return deg
        sideAt := A_TickCount
        return Norm(g.deg + side * 130)
    }
    near := g.dist * Sin(Abs(off) / 57.2958)
    if Abs(off) >= 90 || near >= keep || dist < g.dist * Cos(off / 57.2958) - Sqrt(keep ** 2 - near ** 2)
        return deg
    sideAt := A_TickCount
    return Norm(g.deg + side * (ASin(keep / g.dist) * 57.2958 + 8))
}

; If it ended up in the race after all: a large LEAVE button shows. Clicks it. True if it was there.
LeaveRace() {
    global gateAt
    loop 3 {
        if !(b := FindLeave())
            return A_Index > 1
        Log_("in the race: clicking Leave")
        Hud_("Leaving the race...")
        ReleaseAll()
        MouseMove b.x, b.y - 3
        Sleep 120
        MouseMove b.x, b.y
        Sleep 120
        if !CanWalk()
            return false
        Click b.x, b.y
        gateAt := 0
        Sleep 3000
        if !CanWalk()
            return false
    }
    return false
}
; The middle of a large word LEAVE, or false. Never the one in Roblox's own menu, that one quits the game.
FindLeave() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(0, 0, w, h)
    try
        r := ReadLeave(s.bits, w, h)
    catch
        r := false
    Free(s)
    return r
}
ReadLeave(bits, w, h) {
    img := Buffer(w * h * 4), words := []
    DllCall("RtlMoveMemory", "ptr", img, "ptr", bits, "uptr", img.Size)
    OcrText(img, w, h, words)
    if r := PickLeave(words, h)
        return r
    ; again with only what is pure white: text without a button behind it
    W2 := w // 2, H2 := h // 2, img := Buffer(W2 * H2 * 4, 0xFF), words := [], y := 0
    while y < H2 {
        p := bits + y * 2 * w * 4, x := 0
        while x < W2 {
            if (NumGet(p + x * 8, "uint") & 0xF8F8F8) = 0xF8F8F8
                NumPut("uint", 0xFF000000, img, (y * W2 + x) * 4)
            x++
        }
        y++
    }
    OcrText(img, W2, H2, words)
    if !(r := PickLeave(words, H2))
        return false
    return {x: r.x * 2, y: r.y * 2, h: r.h * 2}
}
PickLeave(words, h) {
    found := false
    for i, k in words {
        if RegExMatch(k.t, "i)^(resume|respawn|reset|experience)$")
            return false
        if !RegExMatch(k.t, "i)^LEAVE[!.]?$") || k.h < h * 0.017
            continue
        if i < words.Length && RegExMatch(words[i + 1].t, "i)^(game|roblox)$") && Abs(words[i + 1].y - k.y) < k.h
            return false
        if !found || k.h > found.h
            found := {x: Round(k.x + k.w / 2), y: Round(k.y + k.h / 2), h: k.h}
    }
    return found
}

; ===================== dashes =====================

; Q while walking ahead: about two seconds of walking in 0.7, then it stands still for a
; moment. Only on a long clear stretch: it goes past things, and it hits whoever is in the way.
FrontDash(dist) {
    global posX, posY
    static last := 0, told := 0
    if !cfg.dash || A_TickCount - last < 5500 || dist < 1 || !place
        return false
    d := LakeSpot(, MAP_DUMMY)              ; a dash is an attack: into the dummy it starts a cutscene
    if d.dist < 0.65 || d.dist < 1.6 && Abs(d.deg) < 90 && d.dist * Sin(Abs(d.deg) / 57.2958) < 0.65 {
        if A_TickCount - told > 5000
            told := A_TickCount, Log_("no dash here, the dummy is " Round(d.dist, 1) " away (" Round(d.deg) " deg)")
        return false
    }
    if (g := GateSpot()) && g.dist < KeepAway() + 0.8 && Abs(g.deg) < 110
        return false                    ; never towards the race gate
    last := A_TickCount
    PressQ()
    a := heading / 57.2958, posX += 0.09 * Sin(a), posY += 0.09 * Cos(a)    ; further than walking
    Log_("front dash (" Round(dist, 1) " to go)")
    return true
}
; Q with A or D: a quick slide to the side, to get around whatever it is stuck on.
SideDash(key) {
    global posX, posY
    static last := 0, before := ""
    if !cfg.dash || A_TickCount - last < 2300
        return false
    if key = before && A_TickCount - last < 15000
        key := key = "a" ? "d" : "a"
    dir := key = "d" ? 90 : -90
    if (g := GateSpot()) && g.dist < KeepAway() + 0.6 && Abs(Norm(g.deg - dir)) < 80
        return false
    last := A_TickCount, before := key
    Send "{w up}{" key " down}"
    Sleep 60
    PressQ()
    Sleep 450
    Send "{" key " up}{w down}"
    a := (heading + dir) / 57.2958, posX += 0.12 * Sin(a), posY += 0.12 * Cos(a)
    Log_("side dash " (dir > 0 ? "right" : "left"))
    return true
}
PressQ() {
    Send "{q down}"
    Sleep 60
    Send "{q up}"
}

; ===================== where on the map =====================

; The race gate and the big tree can be seen from almost everywhere. The map never changes, so
; from the direction and rough distance of both follows where the character is, and so the way
; to the lake. Map: the gate is at 0,0 and the lake straight ahead of it (y); 1 = camera distance.
; Once that worked, it is also known which way the camera looks (north), and one of them is enough.
; Returns the way to the lake {deg, dist, err}, or 0 if it can't tell.
Locate(quiet := false, sure := false) {
    global north, place, treeAt
    seen := [], has := {gate: 0, tree: 0}, big := 0
    for name in ["gate", "tree"] {
        xs := [], ys := []
        for v in sights {
            k := v.marks.%name%
            if !k.n || k.n > (name = "gate" ? 40 : 400)
                continue
            if name = "tree" {
                big := Max(big, k.n)
                if Abs(k.footX - 0.5) < 0.05 && k.footY > 0.42 && k.footY < 0.66      ; something green on the character
                    continue
            }
            g := name = "gate" ? GroundSpotAt(k.x, k.low, v.tilt) : GroundSpotAt(k.footX, k.footY, v.tilt)
            if g.dist < 9
                a := (v.at + g.deg) / 57.2958, xs.Push(g.dist * Sin(a)), ys.Push(g.dist * Cos(a))
        }
        ; Far off: from its width. Other trees can hide a part of it, so it can also be nearer than that.
        fx := [], fy := [], fw := 0, wide := name = "gate" ? 0.45 : 0.68
        for v in sights
            if v.marks.HasOwnProp("far") && (k := v.marks.far.%name%).n && !(name = "tree" && k.cut)
                fw := Max(fw, k.w)
        for v in sights
            if v.marks.HasOwnProp("far") && (k := v.marks.far.%name%).n && (k.w > fw * 0.6 || !fw) {
                g := FarSpot(k.x, k.w, wide, v.tilt), a := (v.at + g.deg) / 57.2958, fx.Push(g.dist * Sin(a)), fy.Push(g.dist * Cos(a))
            }
        if fx.Length && (name = "gate" ? !xs.Length : big < 40) {
            g := WayTo(0, 0, [Middle(fx), Middle(fy)])
            seen.Push(has.%name% := {name: name, at: g.deg, dist: g.dist, tol: 4 + 4 / Max(0.3, g.dist), off: 0.25, most: 0.6})
        } else if xs.Length {       ; all sightings of it together
            g := WayTo(0, 0, [Middle(xs), Middle(ys)])
            seen.Push(has.%name% := {name: name, at: g.deg, dist: Max(0.15, g.dist), tol: (5 + 6 / Max(0.3, g.dist)) * (name = "tree" && big < 10 ? 2 : 1), off: name = "gate" ? 0.35 : big < 10 ? 0.7 : g.dist < 1.5 ? 0.25 : 0.35})      ; far off its foot is hidden
        }
    }
    if k := has.tree
        treeAt := {x: posX + k.dist * Sin(k.at / 57.2958), y: posY + k.dist * Cos(k.at / 57.2958), t: A_TickCount}
    ; The one that is out of view here, but was seen from somewhere else a moment ago
    if seen.Length || north != ""
        for name in ["gate", "tree"] {
            k := name = "gate" ? gateAt : treeAt
            if has.%name% || !k || A_TickCount - k.t > 60000
                continue
            g := WayTo(posX, posY, [k.x, k.y])
            if g.dist > 0.7
                seen.Push({name: name, at: g.deg, dist: g.dist, tol: 15, off: 0.35})
        }
    r := FindPlace(seen, north)
    if !r && seen.Length && north != ""      ; it doesn't fit what is seen now, so it was wrong
        north := "", place := 0, r := FindPlace(seen, north)
    ; Only one of them in view: together with something that could be the lake it is enough, if that
    ; is as far from it as it should be.
    if (!r || !r.both) && seen.Length
        for c in LakeBlobs(sure ? 3 : 0.6) {
            some := seen.Clone(), some.Push(c), q := FindPlace(some, "")
            if q && q.err < 1.2 && (!r || !r.both || q.err < r.err)
                r := q
        }
    ; Right beside the big tree it fills the view, so its direction is useless. But then that is
    ; where it stands, and the gate alone tells the rest.
    if !r && has.gate && has.gate.dist > 1.8 && has.gate.dist < 5.5 && big > 60
        g := WayTo(MAP_TREE[1], MAP_TREE[2], [0, 0]), r := {x: MAP_TREE[1], y: MAP_TREE[2], north: Norm(has.gate.at - g.deg), err: 1.4, both: true, by: "gate, right at the tree"}
    ; Something that could be the lake where it should be: then it is, and tells it exactly
    if r && r.both && !InStr(r.by, "lake") {
        q := 0
        for c in LakeBlobs(2) {
            some := seen.Clone(), some.Push(c), p := FindPlace(some, "")
            if p && p.err < 1.3 && Sqrt((p.x - r.x) ** 2 + (p.y - r.y) ** 2) < 1.2 && (!q || p.err < q.err)
                q := p
        }
        r := q || r
    }
    if !r
        return 0
    ; A poor match far from where it should be by its steps: rather trust those
    if place && place.err < 1.3 && A_TickCount - place.t < 40000 && r.err > 1.3 && !quiet {
        n := place.north / 57.2958, dx := posX - place.px, dy := posY - place.py
        if Sqrt((r.x - place.x - dx * Cos(n) + dy * Sin(n)) ** 2 + (r.y - place.y - dy * Cos(n) - dx * Sin(n)) ** 2) > 1 {
            Log_("that would be " Round(r.x, 1) "," Round(r.y, 1) " (off by " Round(r.err, 1) "): can't be, going by its steps")
            return 0
        }
    }
    if r.both
        north := r.north
    place := {x: r.x, y: r.y, px: posX, py: posY, north: r.north, t: A_TickCount, err: r.err}
    way := WayTo(r.x, r.y, MAP_LAKE)
    if !quiet
        Log_("on the map: " Round(r.x, 1) "," Round(r.y, 1) " (" r.by ", off by " Round(r.err, 1) "), the lake is " Round(way.dist, 1) " away")
    return {deg: Norm(way.deg + r.north - heading), dist: way.dist, err: r.err}
}
; What could be the lake in the last look around, the biggest three.
LakeBlobs(least) {
    out := []
    for v in sights {
        if v.lake.score < least
            continue
        g := GroundSpotAt(v.lake.x, v.lake.y, v.tilt), a := (v.at + g.deg) / 57.2958
        c := {name: "lake", at: v.at + g.deg, dist: Max(0.2, g.dist), tol: 5 + 8 / Max(0.3, g.dist), off: 0.3, score: v.lake.score, x: g.dist * Sin(a), y: g.dist * Cos(a)}
        same := 0
        for i, o in out
            if Sqrt((o.x - c.x) ** 2 + (o.y - c.y) ** 2) < 0.4 + 0.2 * c.dist
                same := i
        if !same
            out.Push(c)
        else if c.score > out[same].score
            out[same] := c
    }
    while out.Length > 3 {
        low := 1
        for i, o in out
            low := o.score < out[low].score ? i : low
        out.RemoveAt(low)
    }
    return out
}
; The middle one of some numbers.
Middle(a) {
    b := a.Clone()
    loop b.Length - 1 {
        i := A_Index
        loop b.Length - i
            if b[i + A_Index] < b[i]
                x := b[i], b[i] := b[i + A_Index], b[i + A_Index] := x
    }
    n := b.Length
    return n & 1 ? b[n // 2 + 1] : (b[n // 2] + b[n // 2 + 1]) / 2
}
WayTo(x, y, to) {
    dx := to[1] - x, dy := to[2] - y
    return {deg: DllCall("msvcrt\atan2", "double", dx, "double", dy, "cdecl double") * 57.2958, dist: Sqrt(dx * dx + dy * dy)}
}
; The spot on the map that fits what is seen best. north = how the camera's directions relate to
; the map's, or "" if that isn't known yet: then two different things have to be seen.
FindPlace(seen, north) {
    by := ""
    for k in seen
        if !InStr(by, k.name)
            by .= (by = "" ? "" : " and ") k.name
    both := InStr(by, " and ")
    if by = "" || !both && north = ""
        return 0
    best := 0, step := 0.25, x0 := -7, x1 := 3, y0 := -1, y1 := 7
    loop 2 {
        x := x0
        while x <= x1 {
            y := y0
            while y <= y1 {
                if 0.79 * y - 0.62 * x < 0.1 {      ; behind the gate is only cliff
                    y += step
                    continue
                }
                g := WayTo(x, y, [0, 0]), t := WayTo(x, y, MAP_TREE), l := WayTo(x, y, MAP_LAKE), sx := 0, sy := 0, err := 0
                if both {
                    for k in seen {
                        a := (k.at - (k.name = "gate" ? g.deg : k.name = "tree" ? t.deg : l.deg)) / 57.2958, much := 1 / k.tol ** 2
                        sx += much * Cos(a), sy += much * Sin(a)
                    }
                    n := DllCall("msvcrt\atan2", "double", sy, "double", sx, "cdecl double") * 57.2958
                } else
                    n := north
                for k in seen {
                    w := k.name = "gate" ? g : k.name = "tree" ? t : l
                    err += (Norm(k.at - w.deg - n) / k.tol) ** 2 + Min(9, ((much := Ln(k.dist / Max(0.1, w.dist))) / (much > 0 && k.HasOwnProp("most") ? k.most : k.off)) ** 2)
                }
                err := Sqrt(err / seen.Length)
                if !best || err < best.err
                    best := {x: x, y: y, north: n, err: err, both: both, by: by}
                y += step
            }
            x += step
        }
        x0 := best.x - 0.25, x1 := best.x + 0.25, y0 := best.y - 0.25, y1 := best.y + 0.25, step := 0.05
    }
    return best.err < 2.5 ? best : 0
}
; Where the lake is from here ({deg, dist}), going by the last known place and the steps since. 0 = not known.
LakeSpot(at := "", to := MAP_LAKE) {
    if !place
        return 0
    n := place.north / 57.2958, dx := posX - place.px, dy := posY - place.py
    w := WayTo(place.x + dx * Cos(n) - dy * Sin(n), place.y + dy * Cos(n) + dx * Sin(n), to)
    return {deg: Norm(w.deg + place.north - (at = "" ? heading : at)), dist: w.dist}
}
; Can something seen at this spot of the view be the lake? Yes as long as the place isn't known.
InPlace(x, y, at := "") {
    if !(l := LakeSpot(at))
        return true
    g := GroundSpot(x, y), off := Abs(Norm(g.deg - l.deg)) / 57.2958
    return Sqrt(g.dist ** 2 + l.dist ** 2 - 2 * g.dist * l.dist * Cos(off)) < 1.2 || off < 0.45 && g.dist > l.dist * 0.5
}
; Is it clear already, before looking all the way around? Either three sightings of the gate and
; the tree fit well, or what is in view fits the place it should be at by its own steps.
KnowsPlace() {
    global north, place
    gates := 0, trees := 0
    for v in sights
        gates += v.marks.gate.n > 0 && v.marks.gate.n <= 40, trees += v.marks.tree.n > 0 && v.marks.tree.n <= 200
    if !(gates + trees)
        return false
    oldPlace := place, oldNorth := north
    expect := place && A_TickCount - place.t < 40000 ? LakeSpot() : 0
    way := Locate(true, true)
    if way && (expect ? way.err < 2 && Apart(way, expect) < 0.6 : north != "" && way.err < 1.1)
        return true
    place := oldPlace, north := oldNorth
    return false
}
; How far apart two spots are that are given as {deg, dist}.
Apart(a, b) => Sqrt(Max(0, a.dist ** 2 + b.dist ** 2 - 2 * a.dist * b.dist * Cos((a.deg - b.deg) / 57.2958)))

; The race gate and the big tree from far off. Both are tall enough to reach the horizon, which is
; always the same row of the view, so hardly anything else can be mistaken for them there.
; The gate: a red banner with white letters over a glowing white door. The tree: a wide stack of dark green.
; {n, x, w}: how sure (0 = not there), where its middle is (0..1) and how wide it is (as a tangent).
FarMarks(bits, w, h, tilt) {
    none := {n: 0, x: 0.5, w: 0}, hz := (0.5 - Tan(tilt / 57.2958) / 1.4004) * h
    if hz < h * 0.02                    ; the camera looks too far down
        return {gate: none, tree: none}
    st := Max(2, Round(h / 270)), cols := 160, rd := [], wh := [], gr := [], gb := [], up := [], x0 := [], x1 := []
    loop cols
        rd.Push(0), wh.Push(0), gr.Push(0), gb.Push(0), up.Push(0), x0.Push(w), x1.Push(0)
    y := Max(Round(hz - h * 0.03), Round(h * 0.036)), yRed := hz + h * 0.07, yEnd := hz + h * 0.24
    while y < yEnd {
        row := bits + y * w * 4, x := y < h * 0.055 ? Round(w * 0.42) : 0, high := y < hz + h * 0.03
        while x < w {
            c := NumGet(row + x * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF
            if r >= 95 {
                if y < yRed
                    if g < r * 0.4 {
                        if (c & 0xFF) < r * 0.55 && (c & 0xFF) > g * 0.8
                            i := x * cols // w + 1, rd[i] += 1, x0[i] := Min(x0[i], x), x1[i] := x
                    } else if (c & 0xFF) >= 238 && g >= 225 && r >= 190 && (c & 0xFF) >= r
                        wh[x * cols // w + 1] += 1
            } else if g >= 28 && g > r * 1.45 && g > (c & 0xFF) * 1.25
                i := x * cols // w + 1, gr[i] += 1, gb[i] += y < yRed, up[i] += high
            x += st
        }
        y += st
    }
    gate := none, i := 1
    while i <= cols {
        if rd[i] < 3 || gb[i] > rd[i] {
            i += 1
            continue
        }
        a := i, z := i, red := 0, white := 0, green := 0
        while i <= cols && i - z <= 5 && gb[i] <= Max(3, rd[i]) {
            if rd[i] >= 3
                z := i
            i += 1
        }
        i := z + 1
        loop z - a + 1
            j := a + A_Index - 1, red += rd[j], white += wh[j], green += gb[j]
        if tracing
            Log_("far gate? cols " a "-" z " red " red " white " white " green " green)
        n := Min(red, white * 1.5)
        if red >= 20 && white >= 10 && green < red * 0.3 && z - a >= 2 && n > gate.n
            gate := {n: n, x: (x0[a] + x1[z]) / 2 / w, w: (x1[z] - x0[a] + st) / h * 1.4004}
    }
    tree := none, i := 1
    while i <= cols {
        if gr[i] < 5 {
            i += 1
            continue
        }
        a := i, z := i, green := 0, high := 0, mid := 0
        while i <= cols && i - z <= 4 {
            if gr[i] >= 5
                z := i, green += gr[i], high += up[i], mid += gr[i] * i
            i += 1
        }
        i := z + 1
        if tracing
            Log_("far tree? cols " a "-" z " green " green " at the horizon " high)
        if green >= 60 && high >= 10 && z - a >= 3 && green > tree.n
            tree := {n: green, x: (mid / green - 0.5) / cols, w: (z - a + 1) / cols * w / h * 1.4004, cut: a <= 2 || z >= cols - 1}
    }
    return {gate: gate, tree: tree}
}
; Where something at the height of the camera is, from its width: {deg, dist} like GroundSpot.
FarSpot(x, tan_, wide, tilt) {
    WinGetClientPos , , &w, &h, WIN
    z := wide / tan_, side := (x - 0.5) * 1.4004 * w / h * z, ahead := z / Cos(tilt / 57.2958) - Cos(tilt / 57.2958)
    return {deg: DllCall("msvcrt\atan2", "double", side, "double", ahead, "cdecl double") * 57.2958, dist: Max(0.3, Sqrt(side ** 2 + Max(0, ahead) ** 2))}
}

; ===================== presents =====================

; The white fish gives a Christmas present, with the buttons "OPEN PRESENT" and "GIFT"
; at the bottom of the screen. This always opens it. It clicks on the words themselves,
; so it can't press GIFT, whatever the size of the window.
WhiteLanded() {
    global presentUntil := cfg.openPresents ? A_TickCount + 15000 : 0      ; the buttons take a few seconds to show
    Log_("that was a white fish" (cfg.openPresents ? ", waiting for its present" : ""))
    if cfg.whitePing
        Notify("White fish caught" (cfg.openPresents ? ", opening the present" : ""), 0xF5C6D0, true)
}
; Opens a present if there is one. After a white fish it waits for the buttons first.
OpenPresent() {
    global presentUntil
    WaitForPick()               ; may still be open from before
    if !cfg.openPresents
        return false
    loop {
        if b := FindPresent()
            break
        if A_TickCount >= presentUntil {
            if presentUntil
                Log_("no present button showed up")
            presentUntil := 0
            return false
        }
        Hud_("Waiting for the present...")
        Sleep 300
        if !running || !WinActive(WIN)
            return false
    }
    presentUntil := 0
    loop 3 {
        Hud_("Opening a present...")
        MouseMove b.x, b.y - 3
        Sleep 120
        MouseMove b.x, b.y          ; Roblox only notices a mouse that moves
        Sleep 120
        if !running || !WinActive(WIN)
            return false
        Click b.x, b.y
        Sleep 1200
        if !running || !WinActive(WIN)
            return false
        if !(b := FindPresent()) {
            Log_("opened a present")
            loop 9 {                ; the box opens
                Sleep 500
                if WaitForPick()
                    break
            }
            return true
        }
    }
    Log_("the present didn't open, trying again later")
    return false
}
; The middle of the words "OPEN PRESENT" in window pixels, or false.
FindPresent() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w * 0.36), y0 := Round(h * 0.76)
    if !words := WhiteWords(x0, y0, Round(w * 0.28), Round(h * 0.16), h, &z)
        return false
    for i, k in words
        if i < words.Length && RegExMatch(k.t, "i)^[O0QC]PEN$") && RegExMatch(words[i + 1].t, "i)^PRE[S5]ENT$") {
            m := words[i + 1]
            if Abs(m.y - k.y) < k.h && m.x > k.x
                return {x: x0 + Round((k.x + m.x + m.w) / 2 / z), y: y0 + Round((k.y + k.h / 2) / z)}
        }
    return false
}
; A "limited emote present" opens a list: PICK A FREE LIMITED EMOTE. Only one can be taken, so it is
; never left to chance: it takes the one chosen in the preferences, and if there is none, or it isn't
; in the list, nothing is pressed until the player has picked. True if the list was open.
WaitForPick() {
    static look := 0
    if A_TickCount < look || !PickOpen()
        return false
    ReleaseAll()
    Log_("a free limited emote to pick" (cfg.emote = "" ? "" : ", looking for " cfg.emote))
    if cfg.emote != "" {
        Hud_("Picking your free limited emote...")
        loop 2
            if TakeEmote(cfg.emote) {
                Log_("took the limited emote " cfg.emote)
                if cfg.emotePing
                    Notify("You caught a LIMITED EMOTE PRESENT! The macro took " StrTitle(cfg.emote) " for you.", 0xF1C40F, true)
                look := A_TickCount + 3000
                return true
            }
        Log_(cfg.emote " could not be taken")
    }
    if cfg.emotePing
        Notify("You caught a LIMITED EMOTE PRESENT! Come and pick your free emote" (cfg.emote = "" ? "." : ", the one you chose couldn't be taken.") " The macro waits.", 0xF1C40F, true)
    gone := 0, tapAt := pingAt := A_TickCount
    while running && gone < 4 {
        Hud_("Pick your free limited emote! The macro waits.")
        Sleep 700
        if !WinActive(WIN) {
            gone := 0
            if !WinExist(WIN)
                break
            continue
        }
        gone := PickOpen() ? 0 : gone + 1
        if A_TickCount - tapAt > 300000 && !gone         ; Roblox throws out who does nothing for 20 minutes
            tapAt := A_TickCount, Send("o")
        if cfg.emotePing && A_TickCount - pingAt > 900000
            pingAt := A_TickCount, Notify("Your free limited emote is still waiting to be picked.", 0xF1C40F, true)
    }
    Log_(gone >= 4 ? "the emote list is closed, fishing on" : "stopped waiting for the emote")
    look := A_TickCount + 3000
    return true
}
; As in the game, December 2026. The ones the player owns already are grey, at the end, and can't be taken.
Emotes() => ["BEAST FORM", "BOUNDLESS RAGE", "DEMON KING", "DIVINE FORM", "EMERGE", "ETERNAL SEAL", "FINAL BOMB", "FINAL SPARK", "FINAL STAND", "FRAME SHATTER"
    , "IMMORTAL WEAPON", "INNER RAGE", "KING OF CURSES", "LAST WILL", "LEGENDARY RAGE", "LIFEFORM", "LIFETIME BARRAGE", "LIGHTNING BLITZ", "MY BROTHER", "NUCLEAR IMPACT"
    , "OVER HEAVEN", "POCKET DIMENSION", "SHADOW ERUPTION", "SPEEDSTER", "STONE SLAYER", "SUPER EMERALDS", "THE FALLEN", "THE STRONGEST", "TRUE AURA", "WOMBO COMBO"]
; Finds the emote in the list, clicks it, and then the button CLAIM <name>, but only if that has the right name.
TakeEmote(name) {
    WinGetClientPos , , &w, &h, WIN
    MouseMove Round(w * 0.5), Round(h * 0.52)
    loop 25 {
        if !running || !WinActive(WIN)
            return false
        Click "WheelUp"
        Sleep 40
    }
    last := "", same := 0, back := false
    loop 100 {
        Sleep 450
        if !running || !WinActive(WIN) || !PickOpen()
            return false
        all := "", at := 0
        for k in EmotesInView() {
            all .= k.name "|"
            if k.name = name
                at := k
        }
        if at && at.y > h * 0.425 {             ; its picture, above the name, is in view as well
            y := Round(at.y - h * 0.045)
            MouseMove at.x, y - 3
            Sleep 120
            MouseMove at.x, y
            Sleep 120
            Click at.x, y
            Sleep 700
            c := ClaimButton()
            if !c || c.name != name {
                Log_("the button says " (c ? "CLAIM " c.name : "nothing yet") ", not taking that")
                return false
            }
            if !running || !WinActive(WIN)
                return false
            MouseMove c.x, c.y - 3
            Sleep 120
            MouseMove c.x, c.y
            Sleep 120
            Click c.x, c.y
            loop 10 {
                Sleep 400
                if !PickOpen()
                    return true
            }
            return false
        }
        same := all = last ? same + 1 : 0, last := all
        if same >= 4 || A_Index = 45 {                          ; the end of the list: once more on the way back up
            if back
                return false
            back := true, same := 0
        }
        MouseMove Round(w * 0.5), Round(h * 0.52)
        Click at || back ? "WheelUp" : "WheelDown"
    }
    return false
}
; The emotes whose names can be read in the list: [{name, x, y}], in window pixels. Grey ones are left out.
EmotesInView() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w / 2 - h * 0.278), w0 := Round(h * 0.556 / 3), y0 := Round(h * 0.356), found := [], have := Map()
    for cut in [105, 145, 70, 125]          ; what is behind the letters differs: try a few times
        loop 3 {
            left := x0 + (A_Index - 1) * w0, lines := []
            for k in SoftWords(left, y0, w0, Round(h * 0.312), h, &z, cut) {
                mid := k.y + k.h / 2, line := 0
                for p in lines
                    if Abs(p.mid - mid) < h * 0.012 * z
                        line := p
                if !line
                    lines.Push(line := {mid: mid, words: []})
                line.words.Push(k)
            }
            for p in lines
                if (n := EmoteName(JoinWords(p.words))) != "" && !have.Has(n)
                    have[n] := true, found.Push({name: n, x: left + w0 // 2, y: y0 + Round(p.mid / z)})
        }
    return found
}
; The button under the list, once an emote is chosen: {name, x, y}, or false.
ClaimButton() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w / 2 - h * 0.278), y0 := Round(h * 0.672), words := SoftWords(x0, y0, Round(h * 0.556), Round(h * 0.044), h, &z)
    text := JoinWords(words)
    if !RegExMatch(text, "^C[L1I]A[I1L]M(.+)$", &m) || (n := EmoteName(m[1])) = ""
        return false
    return {name: n, x: Round(w / 2), y: y0 + Round((words[1].y + words[1].h / 2) / z)}
}
; Reads white words with their soft edges, which works better on small ones. Grey and green ones are left out.
SoftWords(x0, y0, w0, h0, h, &z, cut := 105) {
    s := Snap(x0, y0, w0, h0), z := h < 900 ? 4 : 3, gw := s.w, gh := s.h, W2 := gw * z, H2 := gh * z
    g := Buffer(gw * gh, 0), img := Buffer(W2 * H2 * 4, 0xFF), words := []
    loop gw * gh
        c := NumGet(s.bits + (A_Index - 1) * 4, "uint"), v := Min(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF), v > cut ? NumPut("uchar", Min(255, Round((v - cut) * 2.4)), g, A_Index - 1) : 0
    Free(s)
    loop gh - 1 {
        y := A_Index - 1
        loop gw - 1 {
            x := A_Index - 1, i := y * gw + x
            a := NumGet(g, i, "uchar"), b := NumGet(g, i + 1, "uchar"), d := NumGet(g, i + gw, "uchar"), e := NumGet(g, i + gw + 1, "uchar")
            if !(a | b | d | e)
                continue
            loop z {
                ty := (A_Index - 1) / z, q := ((y * z + A_Index - 1) * W2 + x * z) * 4, l := a + (d - a) * ty, r := b + (e - b) * ty
                loop z
                    n := 255 - Round(l + (r - l) * (A_Index - 1) / z), NumPut("uint", 0xFF000000 | n << 16 | n << 8 | n, img, q + (A_Index - 1) * 4)
            }
        }
    }
    try
        OcrText(img, W2, H2, words)
    return words
}
; Words from left to right, only the letters.
JoinWords(words) {
    list := "", out := ""
    for i, k in words
        list .= (i = 1 ? "" : "`n") Format("{:06}", Round(k.x)) RegExReplace(StrUpper(k.t), "[^A-Z0-9]")
    loop parse Sort(list), "`n"
        out .= SubStr(A_LoopField, 7)
    return out
}
; The emote these letters stand for, with room for a misread letter or two. "" if none is close.
EmoteName(text) {
    best := 99, name := ""
    for e in Emotes() {
        d := Distance(text, k := StrReplace(e, " "))
        if d < best
            best := d, name := e, len := StrLen(k)
    }
    return best <= Max(1, len // 5) ? name : ""
}
; How many letters have to be changed, added or taken away to get from a to b.
Distance(a, b) {
    row := []
    loop StrLen(b) + 1
        row.Push(A_Index - 1)
    loop parse a {
        i := A_Index, c := A_LoopField, prev := row[1], row[1] := i
        loop parse b
            up := row[A_Index + 1], row[A_Index + 1] := Min(up + 1, row[A_Index] + 1, prev + (c = A_LoopField ? 0 : 1)), prev := up
    }
    return row[StrLen(b) + 1]
}
PickOpen() {
    WinGetClientPos , , &w, &h, WIN
    if !words := WhiteWords(Round(w / 2 - h * 0.25), Round(h * 0.29), Round(h * 0.5), Round(h * 0.066), h, &z)
        return false
    n := 0
    for k in words
        n += RegExMatch(k.t, "i)^(P[I1L]CK|FREE|L[I1L]M[I1L]TED|EM[O0]TE)$") ? 1 : 0
    return n >= 2
}
; The words in white writing in a part of the window, or false. z = how much bigger the picture was made.
WhiteWords(x0, y0, w0, h0, h, &z) {
    s := Snap(x0, y0, w0, h0)
    z := h < 650 ? 4 : h < 900 ? 3 : 2, lim := h < 650 ? 165 : 205, W2 := s.w * z, H2 := s.h * z, img := Buffer(W2 * H2 * 4, 0xFF), y := 0, n := 0
    while y < s.h {
        p := s.bits + y * s.w * 4, x := 0
        while x < s.w {
            c := NumGet(p + x * 4, "uint")
            if (c & 0xFF) > lim && ((c >> 8) & 0xFF) > lim && ((c >> 16) & 0xFF) > lim {
                n++
                loop z {
                    q := img.Ptr + ((y * z + A_Index - 1) * W2 + x * z) * 4
                    loop z
                        NumPut("uint", 0xFF000000, q + (A_Index - 1) * 4)
                }
            }
            x++
        }
        y++
    }
    Free(s)
    if n < 100
        return false
    words := []
    try
        OcrText(img, W2, H2, words)
    catch
        return false
    return words
}

; ===================== red auras =====================

; Some characters have a red aura, which looks like a bite all the time. After two false
; bites in a row only a big solid red shape counts: the "!" is a wedge of 100 pixels and
; more, the streaks of an aura are at most 42 wide.
; How much red there is if it's a bite, or 0.
RedMark() {
    if auraMode
        return SolidRed()
    n := CountRed()
    return n >= MinRed() ? n : SolidRed()     ; close up, the mark is higher than that
}
CheckBite(real) {
    global zoomFits, dry := 0
    if real
        zoomFits := true
    global auraMode, falseBites, noBites := 0
    falseBites := real ? 0 : falseBites + 1
    if falseBites >= 2 && !auraMode {
        auraMode := true
        Log_("two false bites: something red is around, now only looking for a solid mark")
    }
}
; Nothing for two whole casts: back to the normal check, in case that one missed them.
NoBite() {
    ; Too close, big hair or a hat hides the "!", or it is above the screen: a bit further out each time.
    ; Once fish were caught like this, only after three casts without a bite.
    global zoomExtra, dry
    if ++dry >= (zoomFits ? 3 : 1) {
        dry := 0, zoomExtra := zoomExtra >= 5 ? 0 : zoomExtra + 1
        Log_("no bite seen, camera " (zoomExtra ? "a bit further out" : "back to the normal distance"))
    }
    global auraMode, falseBites, noBites
    if auraMode && ++noBites >= 2 {
        auraMode := false, falseBites := 0, noBites := 0
        Log_("no solid mark for two casts, back to the normal check")
    }
}
; The side of the biggest solid red square above the character, or 0 if it's too small.
SolidRed() {
    WinGetClientPos , , &w, &h, WIN
    z := Max(1, Round(h / 270)), need := Round(h * 0.056 / z)
    s := Snap(Round(w * 0.38), Round(h * 0.06), Round(w * 0.24), Round(h * 0.46))
    cols := s.w // z, up := [], best := 0, y := 0
    up.Length := cols + 1
    loop cols + 1
        up[A_Index] := 0
    while y < s.h && best < need {
        p := s.bits + y * s.w * 4, was := 0, k := 1
        loop cols {
            c := NumGet(p + (A_Index - 1) * z * 4, "uint"), k++
            old := up[k]
            if (c & 0xFF0000) >= 0xDC0000 && (c & 0xFF00) <= 0x3200 && (c & 0xFF) <= 50
                up[k] := 1 + Min(was, old, up[k - 1]), best := Max(best, up[k])
            else
                up[k] := 0
            was := old
        }
        y += z
    }
    Free(s)
    return best >= need ? best * z : 0
}
; ===================== the path on screen =====================
; A see-through layer over Roblox that shows where the macro is going. The macro reads the
; screen itself, so Windows keeps this layer out of every screen capture. If it can't do that
; (before Windows 10 version 2004), the layer stays off.

; It is going to this spot now. go = the way it really turns, if it has to go around the gate.
Aim(deg, dist, text, colour, go := "") {
    global aimAt
    k := {text: text, colour: colour, x: posX + dist * Sin((heading + deg) / 57.2958), y: posY + dist * Cos((heading + deg) / 57.2958), via: 0}
    if go != "" && Abs(Norm(go - deg)) > 6 {
        d := Min(dist, 0.7), a := (heading + go) / 57.2958
        k.via := {x: posX + d * Sin(a), y: posY + d * Cos(a)}
    }
    aimAt := k
}
AimNote(text) {
    global aimAt := {text: text, colour: 0xFFFFFF, x: "", y: "", via: 0}
}
LayerOn() {
    global trail := [], aimAt := 0
    if cfg.showPath
        SetTimer(DrawLayer, 100)
}
LayerOff() {
    SetTimer(DrawLayer, 0)
    if layer && layer.shown
        layer.g.Hide(), layer.shown := false
}
MakeLayer() {
    g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000020")
    g.BackColor := "010203"
    WinSetTransColor "010203", g
    DllCall("SetWindowDisplayAffinity", "ptr", g.Hwnd, "uint", LAYER_HIDDEN)
    DllCall("GetWindowDisplayAffinity", "ptr", g.Hwnd, "uint*", &got := 0)
    if !(ok := got = LAYER_HIDDEN)
        Log_("this Windows can't hide the path from the macro, so it isn't shown")
    return {g: g, ok: ok, shown: false, x: 0, y: 0, w: 0, h: 0}
}
; Where a spot of the ground is on screen (the reverse of GroundSpotAt). ahead <= 0 for "behind the camera".
OnScreen(x, y, w, h) {
    dx := x - posX, dy := y - posY, a := heading / 57.2958, p := lookDown / 57.2958
    side := dx * Cos(a) - dy * Sin(a), ahead := dx * Sin(a) + dy * Cos(a)
    far := 1 + ahead * Cos(p)
    if far < 0.12
        return {x: w * 0.5 + side * w * 3, y: h * 1.5, ok: false}
    return {x: w * (0.5 + side / far / (1.4004 * w / h)), y: h * (0.5 - Sin(p) * ahead / far / 1.4004), ok: true}
}
DrawLayer() {
    global layer
    static busy := false
    if busy || !layer && !(layer := MakeLayer()) || !layer.ok
        return
    if !running || !WinActive(WIN) {
        if layer.shown
            layer.g.Hide(), layer.shown := false
        return
    }
    busy := true
    try {
        WinGetClientPos &x, &y, &w, &h, WIN
        if !layer.shown || x != layer.x || y != layer.y || w != layer.w || h != layer.h {
            layer.g.Show(Format("NoActivate x{} y{} w{} h{}", x, y, w, h))
            layer.shown := true, layer.x := x, layer.y := y, layer.w := w, layer.h := h
        }
        ; drawn in plain memory: text is many times faster there
        bi := Buffer(40, 0), NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", 32, bi)
        dc := DllCall("GetDC", "ptr", layer.g.Hwnd, "ptr"), mem := DllCall("gdi32\CreateCompatibleDC", "ptr", dc, "ptr")
        bmp := DllCall("gdi32\CreateDIBSection", "ptr", dc, "ptr", bi, "uint", 0, "ptr*", 0, "ptr", 0, "uint", 0, "ptr"), old := DllCall("gdi32\SelectObject", "ptr", mem, "ptr", bmp, "ptr")
        Box_(mem, 0, 0, w, h, 0x010203)
        PaintPath(mem, w, h)
        PaintMap(mem, h)
        DllCall("gdi32\BitBlt", "ptr", dc, "int", 0, "int", 0, "int", w, "int", h, "ptr", mem, "int", 0, "int", 0, "uint", 0xCC0020)
        DllCall("gdi32\SelectObject", "ptr", mem, "ptr", old), DllCall("gdi32\DeleteObject", "ptr", bmp)
        DllCall("gdi32\DeleteDC", "ptr", mem), DllCall("ReleaseDC", "ptr", layer.g.Hwnd, "ptr", dc)
    } finally
        busy := false
}
PaintPath(dc, w, h) {
    last := trail.Length ? trail[trail.Length] : 0
    if !last || Abs(posX - last.x) + Abs(posY - last.y) > 0.05
        trail.Push({x: posX, y: posY})
    if trail.Length > 400
        trail.RemoveAt(1, 100)
    for i, k in trail                               ; where it came from
        if trail.Length - i < 60 && (q := OnScreen(k.x, k.y, w, h)).ok
            Dot_(dc, q.x, q.y, 3, 0xB0B0B0)
    if gateAt {                                     ; no closer to the race gate than this
        r := KeepAway(), was := 0
        loop 25 {
            a := A_Index * 15 / 57.2958, q := OnScreen(gateAt.x + r * Sin(a), gateAt.y + r * Cos(a), w, h)
            if was && was.ok && q.ok
                Line_(dc, was.x, was.y, q.x, q.y, 3, 0xFF4040)
            was := q
        }
    }
    if !(k := aimAt)
        return
    if k.x != "" {
        from := {x: w * 0.5, y: h * 0.5}
        if k.via {
            q := Inside(OnScreen(k.via.x, k.via.y, w, h), w, h)
            Line_(dc, from.x, from.y, q.x, q.y, 6, k.colour), from := q
        }
        q := OnScreen(k.x, k.y, w, h), e := Inside(q, w, h)
        Line_(dc, from.x, from.y, e.x, e.y, 6, k.colour)
        Ring_(dc, e.x, e.y, 16, 5, k.colour)
        d := Sqrt((k.x - posX) ** 2 + (k.y - posY) ** 2)
        Text_(dc, Min(e.x + 26, w - 330), Max(8, e.y - 40), k.text "  " Round(d / WALK_SPEED) " s", 22, k.colour)
    }
    Text_(dc, Round(w * 0.5) - 140, Round(h * 0.12), k.text, 26, k.colour)
}
; Off the screen? Then the edge of it in that direction.
Inside(q, w, h) {
    x := q.x - w * 0.5, y := q.y - h * 0.5
    f := Max(1, Abs(x) / (w * 0.5 - 60), Abs(y) / (h * 0.5 - 60))
    return {x: w * 0.5 + x / f, y: h * 0.5 + y / f}
}
; The small map: the gate, the lake, the big tree, and where it thinks it is.
PaintMap(dc, h) {
    s := 27, left := 14, top := Round(h * 0.15), mw := 244, mh := 216
    Box_(dc, left, top, mw, mh, 0x1A1D22)
    Text_(dc, left + 8, top + 4, place ? "Where it thinks it is" : "Doesn't know where it is yet", 15, 0xC8CCD4)
    px := (x) => left + 170 + x * s, py := (y) => top + mh - 14 - y * s
    Dot_(dc, px(MAP_LAKE[1]), py(MAP_LAKE[2]), 13, 0x3C9BE8), Text_(dc, px(MAP_LAKE[1]) + 15, py(MAP_LAKE[2]) - 9, "Lake", 14, 0x3C9BE8)
    Dot_(dc, px(0), py(0), 6, 0xFF4040), Text_(dc, px(0) + 9, py(0) - 9, "Gate", 14, 0xFF4040)
    Dot_(dc, px(MAP_TREE[1]), py(MAP_TREE[2]), 7, 0x3FBF5F), Text_(dc, px(MAP_TREE[1]) - 38, py(MAP_TREE[2]) - 9, "Tree", 14, 0x3FBF5F)
    if !place
        return
    n := place.north / 57.2958
    for k in trail {
        q := OnMap(k.x, k.y, n)
        if q.x > -6 && q.x < 2.6 && q.y > -0.4 && q.y < 6.6
            Dot_(dc, px(q.x), py(q.y), 1, 0xB0B0B0)
    }
    q := OnMap(posX, posY, n), a := (heading - place.north) / 57.2958
    x := px(Max(-6, Min(2.6, q.x))), y := py(Max(-0.4, Min(6.6, q.y)))
    Line_(dc, x, y, x + 16 * Sin(a), y - 16 * Cos(a), 3, 0xFFE040), Dot_(dc, x, y, 5, 0xFFE040)
}
OnMap(x, y, n) {
    dx := x - place.px, dy := y - place.py
    return {x: place.x + dx * Cos(n) - dy * Sin(n), y: place.y + dy * Cos(n) + dx * Sin(n)}
}
Bgr(c) => (c & 0xFF) << 16 | c & 0xFF00 | c >> 16
Box_(dc, x, y, w, h, colour) {
    r := Buffer(16), NumPut("int", Round(x), "int", Round(y), "int", Round(x + w), "int", Round(y + h), r)
    b := DllCall("gdi32\CreateSolidBrush", "uint", Bgr(colour), "ptr")
    DllCall("FillRect", "ptr", dc, "ptr", r, "ptr", b), DllCall("gdi32\DeleteObject", "ptr", b)
}
Line_(dc, x1, y1, x2, y2, size, colour) {
    p := DllCall("gdi32\CreatePen", "int", 0, "int", size, "uint", Bgr(colour), "ptr"), old := DllCall("gdi32\SelectObject", "ptr", dc, "ptr", p, "ptr")
    DllCall("gdi32\MoveToEx", "ptr", dc, "int", Round(x1), "int", Round(y1), "ptr", 0), DllCall("gdi32\LineTo", "ptr", dc, "int", Round(x2), "int", Round(y2))
    DllCall("gdi32\SelectObject", "ptr", dc, "ptr", old), DllCall("gdi32\DeleteObject", "ptr", p)
}
Dot_(dc, x, y, r, colour) => Ring_(dc, x, y, r, 1, colour, true)
Ring_(dc, x, y, r, size, colour, full := false) {
    p := DllCall("gdi32\CreatePen", "int", 0, "int", size, "uint", Bgr(colour), "ptr"), old := DllCall("gdi32\SelectObject", "ptr", dc, "ptr", p, "ptr")
    b := full ? DllCall("gdi32\CreateSolidBrush", "uint", Bgr(colour), "ptr") : DllCall("gdi32\GetStockObject", "int", 5, "ptr"), oldB := DllCall("gdi32\SelectObject", "ptr", dc, "ptr", b, "ptr")
    DllCall("gdi32\Ellipse", "ptr", dc, "int", Round(x - r), "int", Round(y - r), "int", Round(x + r + 1), "int", Round(y + r + 1))
    DllCall("gdi32\SelectObject", "ptr", dc, "ptr", old), DllCall("gdi32\SelectObject", "ptr", dc, "ptr", oldB), DllCall("gdi32\DeleteObject", "ptr", p)
    if full
        DllCall("gdi32\DeleteObject", "ptr", b)
}
Text_(dc, x, y, text, size, colour) {
    static fonts := Map()
    if !fonts.Has(size)     ; 3 = no smooth edges: those would mix with the see-through colour
        fonts[size] := DllCall("gdi32\CreateFontW", "int", -size, "int", 0, "int", 0, "int", 0, "int", 700, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "uint", 3, "uint", 0, "str", "Segoe UI", "ptr")
    old := DllCall("gdi32\SelectObject", "ptr", dc, "ptr", fonts[size], "ptr")
    DllCall("gdi32\SetBkMode", "ptr", dc, "int", 1)
    r := Buffer(16)
    for k in [[2, 2, 0x101010], [0, 0, colour]] {
        DllCall("gdi32\SetTextColor", "ptr", dc, "uint", Bgr(k[3]))
        NumPut("int", Round(x + k[1]), "int", Round(y + k[2]), "int", Round(x) + 600, "int", Round(y) + 50, r)
        DllCall("user32\DrawTextW", "ptr", dc, "str", text, "int", StrLen(text), "ptr", r, "uint", 0x800)   ; far faster than TextOut, if the box is small
    }
    DllCall("gdi32\SelectObject", "ptr", dc, "ptr", old)
}

; ===================== hits and respawns =====================

; A hit throws you somewhere else and a respawn even further, so what was remembered about the
; place is wrong from then on. The health bar in the top right corner tells: it only shows while
; you are hurt, it shrinks with every hit, and it is empty when you are out.

; 0 - 1 (0 = empty: out, until the respawn), or "" when there is no bar (all healthy).
Health() {
    WinGetClientPos , , &w, , WIN
    s := Snap(w - 150, 8, 140, 22), h := ReadHealth(s.bits, s.w)
    Free(s)
    return h
}
; bits = the 140 x 22 pixels from 150 left of the window's right edge, 8 below its top.
ReadHealth(bits, w) {
    c := NumGet(bits + (10 * w + 18) * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    mx := Max(r, g)
    if mx < 140 || b > 0.65 * mx || mx - Min(r, g, b) < 110
        return EmptyBar(bits, w) ? 0 : ""
    if Alike(NumGet(bits + (10 * w + 2) * 4, "uint"), r, g, b)      ; goes on to the left of it: something else
        return ""
    n := 0
    loop 39 {
        x := 15 + A_Index * 3
        if !Alike(NumGet(bits + (7 * w + x) * 4, "uint"), r, g, b) || !Alike(NumGet(bits + (13 * w + x) * 4, "uint"), r, g, b)
            break
        n := A_Index
    }
    return n ? n / 39 : ""
}
; The empty bar: grey, with a thin dark frame above and below.
EmptyBar(bits, w) {
    n := 0
    loop 20 {
        x := 22 + A_Index * 5, ok := true
        for y in [[2, 6], [21, 17]] {
            c := NumGet(bits + (y[1] * w + x) * 4, "uint"), edge := Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
            c := NumGet(bits + (y[2] * w + x) * 4, "uint"), mn := Min((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF), mx := Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
            if edge > 62 || mn < edge + 18 || mn < 45 || mx > 150 || mx - mn > 50
                ok := false
        }
        n += ok
    }
    return n >= 18
}
Alike(c, r, g, b) => Abs(((c >> 16) & 0xFF) - r) < 45 && Abs(((c >> 8) & 0xFF) - g) < 45 && Abs((c & 0xFF) - b) < 45
; The screen goes all black for a moment when you respawn.
ViewBlack() {
    WinGetClientPos , , &w, &h, WIN
    for part in [0.35, 0.6, 0.75] {
        s := Snap(0, Round(h * part), w, 1), lit := 0
        loop 40
            c := NumGet(s.bits + Integer((A_Index - 0.5) * w / 40) * 4, "uint"), lit := Max(lit, (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
        Free(s)
        if lit > 4
            return false
    }
    return true
}
; Keeps an eye on it. Sets hurtAt at every hit and diedAt when the health is gone.
WatchHealth() {
    global hp, hurtAt, diedAt
    static next := 0, low := 0, none := 0, dark := 0, empty := 0
    if A_TickCount < next || !WinActive(WIN)
        return
    next := A_TickCount + 200, h := Health(), empty := h = 0 ? empty + 1 : 0
    if h = 0 {
        if empty = 2 && !diedAt
            diedAt := A_TickCount, hp := "", low := 0, Log_("health is all gone")
    } else if h = "" {
        if hp != "" && ++none >= 3 {            ; gone: either all healed or out
            if hp < 0.8
                diedAt := A_TickCount, Log_("health is gone (last " Round(hp * 100) "%)")
            hp := "", low := 0
        }
    } else {
        none := 0
        if h >= (hp = "" ? 0.97 : hp - 0.04)
            hp := h, low := 0
        else if ++low >= 2                      ; twice: one look alone can be spoiled by a flash
            hurtAt := A_TickCount, hp := h, low := 0
    }
    dark := ViewBlack() ? dark + 1 : 0
    if dark >= 2 && !diedAt
        diedAt := A_TickCount - 6000, Log_("the screen is black")
}
; While fishing: was it hit? Waits for the last hit of a row.
Hurt() {
    global hurtAt
    WatchHealth()
    if diedAt
        return true
    if !hurtAt || A_TickCount - hurtAt < 600
        return false
    hurtAt := 0
    return true
}
; While walking (from the Track timer, so it only leaves notes). thrown ends the walk: look again.
; With the lake in view it can just walk on, as long as it forgets the rest.
WatchWalk() {
    global thrown, forgot, hurtAt
    if GetKeyState("RButton") || thrown         ; not while the camera turns
        return
    WatchHealth()
    if diedAt
        thrown := true
    else if hurtAt && A_TickCount - hurtAt > 900 {
        hurtAt := 0
        if A_TickCount - lakeAt < 500
            forgot := true
        else
            thrown := true
        Log_("hit on the way (health " (hp = "" ? 100 : Round(hp * 100)) "%), " (thrown ? "looking again where it is" : "the lake is in view, walking on"))
    }
}
; Everything it knew about where it is.
Forget() {
    global place := 0, north := "", gateAt := 0, treeAt := 0, seekDist := 0, forgot := false
}
; The camera all the way out: the mouse wheel does it in half a second, holding O takes three.
ZoomOut() {
    if !WinActive(WIN)
        return
    WinGetClientPos , , &w, &h, WIN
    MouseMove w * 0.3, h * 0.7
    Sleep 30
    loop 25 {
        Send "{WheelDown}"
        Sleep 15
    }
    Sleep 150
}
ZoomIn() {
    if !WinActive(WIN)
        return
    WinGetClientPos , , &w, &h, WIN
    MouseMove w * 0.3, h * 0.7
    Sleep 30
    loop 30 {
        Send "{WheelUp}"
        Sleep 15
    }
    Sleep 150
}
; The emote wheel (key B) blocks the camera and has Robux buttons on it: never click while it is
; open, close it. True if it was open.
CloseWheel() {
    if !WinActive(WIN) || !WheelOpen()
        return false
    Log_("the emote wheel is open, closing it")
    Send "b"
    Sleep 500
    return true
}
WheelOpen() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w / 2 - h * 0.045), y0 := Round(h * 0.33)
    s := Snap(x0, y0, Round(w / 2 + h * 0.39) - x0, Round(h * 0.34))
    r := WheelIn(s, w, h, x0, y0), Free(s)
    return r
}
WheelIn(s, w, h, x0, y0) {
    z := h / 1080, gold := 0, texts := 0
    loop 8 {                                ; the gold coin in the middle
        a := (A_Index - 1) * 30 / 57.2958
        c := NumGet(s.bits + ((Round(h * 0.4815 + 36 * z * Sin(a)) - y0) * s.w + Round(w / 2 + 36 * z * Cos(a)) - x0) * 4, "uint")
        r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF
        gold += r > 165 && r < 225 && g > r * 0.68 && g < r * 0.86 && (c & 0xFF) < 45
    }
    for y in [384, 530, 676, 418, 564] {    ; the green prices on the right, and no green in between
        n := 0
        loop 8 {
            p := s.bits + ((Round((y - 9 + A_Index * 2) * z) - y0) * s.w) * 4
            loop 40 {
                c := NumGet(p + (Round(w / 2 + (324 + A_Index * 2) * z) - x0) * 4, "uint"), g := (c >> 8) & 0xFF
                n += g > 170 && g > 1.3 * ((c >> 16) & 0xFF) && g > 1.15 * (c & 0xFF)
            }
        }
        texts += A_Index <= 3 ? n > 30 : n < 5
    }
    return gold >= 7 || texts = 5
}
; Waits until it is back on its feet after a respawn. Does nothing if it wasn't out.
Recover() {
    global diedAt, hurtAt := 0, hp, lakeNear
    if !diedAt
        return
    lakeNear := false, clear := 0, end := diedAt + 25000
    ReleaseAll()
    Log_("waiting for the respawn")
    while running && WinActive(WIN) && !HopDue() && A_TickCount < end {
        Hud_("Waiting for the respawn...")
        clear := ViewBlack() || Health() = 0 ? 0 : clear || A_TickCount
        if A_TickCount - diedAt > 6500 && clear && A_TickCount - clear > 700
            break
        Sleep 100
    }
    diedAt := 0, hurtAt := 0, hp := ""
}
; Walks to the lake from anywhere, as often as it gets thrown back. True once the Fish prompt shows.
WalkToLake() {
    global thrown := false
    start := A_TickCount, end := start + WALK_MAX_MS
    loop {
        Recover()
        thrown := false
        if WalkOnce(start, end)
            return true
        again := thrown && running && WinActive(WIN) && !HopDue() && A_TickCount < start + 3 * WALK_MAX_MS
        thrown := false
        if !again
            return false
        end := Max(end, A_TickCount + 90000)
    }
}

; ===================== credits =====================

BuildCredits(g, p) {
    small := (text, opts) => (g.SetFont("s9 c98A0AE"), Put(p, "Text", opts, text), g.SetFont("s10 cE6E8EC"))
    big := (text, opts) => (g.SetFont("s15 cFFFFFF"), Put(p, "Text", opts, text), g.SetFont("s10 cE6E8EC"))
    small("MADE BY", "x16 y58 w408 h18")
    Put(p, "Text", "x16 y80 w408 h128 Background1D212A", "")
    if pic := RoundPicture(AZURITH_PIC(), Round(96 * A_ScreenDPI / 96))
        Put(p, "Picture", "x32 y96 w96 h96 Background1D212A", "HBITMAP:" pic)
    big("Azurith", "x148 y100 w260 h30 Background1D212A")
    Put(p, "Text", "x148 y134 w260 h44 Background1D212A", "Made this macro.`nAlways free, always open source.")
    small("INSPIRED BY", "x16 y226 w408 h18")
    Put(p, "Text", "x16 y248 w408 h128 Background1D212A", "")
    if pic := RoundPicture(ANANAS_PIC(), Round(96 * A_ScreenDPI / 96))
        Put(p, "Picture", "x32 y264 w96 h96 Background1D212A", "HBITMAP:" pic)
    big("Ananas", "x148 y268 w260 h30 Background1D212A")
    Put(p, "Text", "x148 y302 w260 h44 Background1D212A", "Inspired the lake detection, and the server hop when you get hit.")
}
; One of the pictures below, round and in this size (pixels), or 0 when Windows can't read it: then the page just has none.
RoundPicture(data, size) {
    bytes := 0, bmp := 0, small := 0, draw := 0, brush := 0, out := 0, token := 0
    if !DllCall("crypt32\CryptStringToBinaryW", "str", data, "uint", 0, "uint", 1, "ptr", 0, "uint*", &bytes, "ptr", 0, "ptr", 0)
        return 0
    raw := Buffer(bytes)
    DllCall("crypt32\CryptStringToBinaryW", "str", data, "uint", 0, "uint", 1, "ptr", raw, "uint*", &bytes, "ptr", 0, "ptr", 0)
    lib := DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    start := Buffer(24, 0), NumPut("uint", 1, start)
    if !lib || DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", start, "ptr", 0)
        return 0
    if stream := DllCall("shlwapi\SHCreateMemStream", "ptr", raw, "uint", bytes, "ptr") {
        if !DllCall("gdiplus\GdipCreateBitmapFromStream", "ptr", stream, "ptr*", &bmp) {
            DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", size, "int", size, "int", 0, "int", 0xE200B, "ptr", 0, "ptr*", &small)     ; see-through around the circle
            DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", small, "ptr*", &draw)
            DllCall("gdiplus\GdipSetInterpolationMode", "ptr", draw, "int", 7)
            DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", draw, "int", 2)
            DllCall("gdiplus\GdipSetSmoothingMode", "ptr", draw, "int", 4)
            DllCall("gdiplus\GdipCreateTexture", "ptr", bmp, "int", 0, "ptr*", &brush)
            DllCall("gdiplus\GdipScaleTextureTransform", "ptr", brush, "float", size / 192, "float", size / 192, "int", 0)
            DllCall("gdiplus\GdipFillEllipse", "ptr", draw, "ptr", brush, "float", 1.5, "float", 1.5, "float", size - 3, "float", size - 3)
            DllCall("gdiplus\GdipDeleteBrush", "ptr", brush)
            DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "ptr", small, "ptr*", &out, "uint", 0)
            DllCall("gdiplus\GdipDeleteGraphics", "ptr", draw)
            DllCall("gdiplus\GdipDisposeImage", "ptr", small)
            DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
        }
        ObjRelease(stream)
    }
    DllCall("gdiplus\GdiplusShutdown", "ptr", token)
    return out
}
; Small JPEGs, 192 pixels wide, written as text so the macro stays one file.
ANANAS_PIC() => ""
    . "/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAQCAwMDAgQDAwMEBAQEBQkGBQUFBQsICAYJDQsNDQ0LDAwOEBQRDg8TDwwMEhgSExUWFxcXDhEZGxkWGhQWFxb/2wBDAQQEBAUFBQoGBgoWDwwPFhYWFhYWFhYWFhYW"
    . "FhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhb/wAARCADAAMADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIh"
    . "MUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXG"
    . "x8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAV"
    . "YnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq"
    . "8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD5BooorqMQooooAKKKm0+0ur67S1s7eSeaQ4WONSzH8KErgQ1LZWtzeXK29pby3Er/AHY4kLMfwFeo+CfhEZFS58SXLJnn7JbkZ+jP/QfnXqnh3SNH0W2FtpdjDbRgchF5"
    . "b3J6k+5NelQy2pPWei/EDxHw78JPFOoxrNdi302I8/6Q+Xx/urn8iRXXaT8GdFiXOo6teXTgcCFViUn8dx/UV6S4kLHc/GeABVnSYluNVtbZeTNcRp+bAV2zy+jTpSlbVLqa01HmSeo7xD8D/hlo+p/2ZBp/kX8M"
    . "ER8y+upHt7h2jVirHP7psk4JBX1Irn73wB4a027ezvPCtpbzpy0csAJx2IJzkHsQcGvSPG8733inULpxkyXL4HoAcAfkKpQTE2S2OoW326xX7kLttkt894ZOsZ9uVPcd6/KalavJ352/mz72jgKUYK0F9yPPR4O8"
    . "INhZfDenlc5ysIU/mKs2Hwl8Ca1Izf2N5QC/egnkTB+mcfpXX6h4amW0k1HTpmvbCPmTMe2e1H/TaPsP9tcqfarnhKPybOSRP4n6joamGLrJ+7N/eerluX4SvXUZ04teaR5jr/7OugTITpGt39nIegnVZ0H5BT+p"
    . "rz3xT8DvGmlQSz2S2uqpDkultIRKF/vbGAyP90kjvivqyFXliMgjbC9TjgfjW3p+l2Nz4dSQ2sk0+ZHE8L7Wt2A4B+vb8a61m2Jpdb+ptmnDGUyheMOWTdvdf6PQ/PPULO7sblra9tZraZesc0ZRh+BqGvs/xT4b"
    . "0nXbY2uo6dbTiQ8xyRgK5PdD/A/sMZ7Y6V5f8Q/2dHktZNU8BXzXMQz/AKDeEK+R1VHP8mx7mvXw2b0qjUai5X+B8fmPCWJw95UJc67bS/yfyd32PAKKt67pepaLqkum6tYz2V3AcSQzoVZfwPb371Ur1001dHyc"
    . "ouLs1qFFFFAgooooAKKKKACiiu1+EfgK48VXn2y83waVA2HkHDTN/cX+p7U0m3ZF06cqkuWK1K3wu8Ban4z1DEci2Wnxtie9lXKr/sqP4m9vzIr3Hw34R0Hwxa/ZtJTe54kuHAMkn1P9BxWrZWNtp+mxWllAkFtA"
    . "u2ONBgKKmt7YSjJbAr08LCMJX6nesN7ON+pFsHQGhBtHT8a6LRdAjmiElzdRwhvuhjyasz6TbQhHTM6HggHjIr0XmGHi7J6nMsPUlucuAXO0Zyfaui+HmmpN4t01SGJW6RySOPlO7+lX7DTry/u4bHS9MLzynEcc"
    . "Me52PtXsvgP4b2uj+TfeJWSbUEXctjbPhIsjH71x164wP1rw86z+hRw01J2umtzWjQ9nNN6nl3h/wzrfifUJRo+mz3JaQl3VcRpk55c8D867fTPhBDbRK/iPxLa2bn70FonnOPYk8Z/CvQdT1U29uunadAkccQCi"
    . "C3URxRex7L+JJ9q53xJd22l6LLq2va1Fplih+eVBjJ/uqzfMzH0UCvxPH8RRjL2eFhzPu9F8lu/vPeeYYiX2uVeW/wB4af4T+G2jSpeO2rTzRfdneYxgdj0IGD6GqN+fhDaRnZpNtGpJJZm3DP8AwEnmuS0C61zx"
    . "3O154b0xdG0QZxq+pRCe7uRnkwo+VQf7TZ9ga3hoemaUnnTl7qVcA3l7I00jn23dPYKB9K44Zpiv+Xiir9Ev1bZxTrVJS5ud39Spdn4fXFu40zdGjk58rzkU/UhcfrWS2lRNbvFo+sypG+C8Mj+YrHsezD9a6qGx"
    . "1G6RZ5ZY9Ksuf3k43SyD/ZQdPxz+FSSaf4dhiWS4spbsDlZr+TBf3CAMx/QV6uG9q3zOVhxx+Kou8Kj+88s1u2nspPJv7Vo0kO1ZM74n9t3Y+xAp2lRX5897Wch40y2SSZF9HHfH94cjvkV3HiBNKnhZLK0CRuNs"
    . "kHzGNx9Gzj8MD2rAudHssg2wmtHUcPBKVI/mK9aOJVrS+8+locWudFQxcLyW0l/kcf4+8KaB488MTWviS2j+12qnybkMFngJGQVPdTx6g18pfEzwBrHg663zr9p0+RsQ3ka/Kf8AZYfwt+h7E19qy6eDJAZjFGbY"
    . "Epdop3BuxK9Bnv8Awn/ZPNV9T0TRdT0i80zVNOgkkv4H+aT5oZwBndGfw+71BOfevWwWZypO28extiaGWZ1TbTtV6SX5NdvxXQ+BqK7740/Dm48I3hv7APNpE74Vjy1sx/gY+nofwPPXga+qpVYVYKcHofn+OwOI"
    . "wNeVDERtJf1dd0FFFFaHIFFFWNJsbrUtTg0+yiMtxcyLHEg/iYnAoGk27I6D4UeD5/F/iIW5Lx2Nvh7uZeoXso/2j2/E9q+qdM8LQaV4dtktbYRxQqAluo4Cf41z3gXwraeE/DFvplqFZ1G+4lxzNL3b6dh6ACuq"
    . "0zUp/MUysziPnbuPNa0eWS03Pchh5YamnbXqX7DQ7HWNO/dxm3fOBgYOa5vXNGv9LuTC469GB4I9a6+HU47aaW5tl3CQZXf/AAmqusajJq2nyW918pJyhRehranTr/EloDxEIyauYXhe3vbmbyWAZI+c+hr2r4Y/"
    . "D4a7pFwryLBjbJH5o79Dx1wf6V5r8PIb2y1GO3iUyC4cICFyzMTgYr2jTPEVh4I8IajqFvtuRYv5N1dM3/H3eHpBGf7kefmb14Hevn85zGnh/dqO1rvzsROXWPU2NO0/SvBc8Hh/QYluvEOpg75cfMqD7zE/wRr+"
    . "vA5JrN+IXjXTNCvbfw9Yo+oapdsFSGF9rzyEdS3OxQMkk9F57jPK2/iqTwj8K7/x5fyfbPEXiudorBW6+WCQgA7IOWP1Fct+zjo9xqviqfXtXuXurqdnUzyH7qDDSv7AlkUexavyrNc0lWhzSV3Lp2T2X6yfXYUI"
    . "2Z6fr2oaf4O8HyeJPEtwknlArFFCu0SuekcKnoCe55PJJr57TUrj4o+NpNa8ZXMsOjWDKIdOtOTIzHEdrAvQu5xlj2yTgVZ/aG8ZSeM/GLrbSMNJ00mCxiB+UgcGTHqcflT/ANm6ys08XyavqUu220uJ5Y9x+SE7"
    . "SZJj/uRg493Ud682mlCN4q7/ADf9fchN3Z7Tr+uWfg3wZBf67HDbglYLDSLQbt0mMLDH3cjoWP6DAqfwrpOqX5Or+JGWCY/OLVRmOzH90n+N8dug968F1v4mLf8Ajy58f6lai5excW3h3S3P7u2XOWlYf3gn5u47"
    . "LX0dompW2t6VZXVtcKthdRLMrjn5SM8+45GPWtacFSmrq/8An/kF7lPUSLi5X7NF0OIw/wA3/AmJ+8f0A7VhX8LSbnfLEtyx5yfrXc3sVvKrQWkf2aML+8kbkwx+/wDtt6emB61xEerW2v6rJHooE1hZObczodyy"
    . "S55jQj77A8sw4BwB3x6M/aJ3vf8AIzujLntnEUkoHyIQCfc5wP0NZt2u443FWHRh2/xHtXW+I4oYNumQnc1qT9qkB+VpiOVB/wBkYX65rFurR0026JAV1kjUZ7EhjXp09Xy9jJ7GLFKzhlI2SKcMBzj0I9QaoXPn"
    . "ESWyW4m2ASSWO7Hmrn/WQN/Cw9PXjjPNm9Lm0+2RoxaHIlRfvFR99R7jqPce9QT3ETWbyyXdsl/pqi4gdpAouIipII5+66gg+jD2FaU5S5vdLw9WpRqKcHqcN4ltLPUtNuXfF/pdzmOdZY9skRPBWVexz/EO/oeK"
    . "+YPi14Om8I+IPKiLS6fc5e0mPPHdGP8AeH6jBr6+8U3vhhrm51ey1oWN99jD+R9mLi/dshQ4+6BhcM+SCCowcVQ8X+BPA/xA0dvCliupWepSWf2hL25uYvsUcuAVYlsMgBJXaoyQSBur6rLJ1qclJ6J7o+tzbG0M"
    . "0wEfbRaqRWkrbeTfVPp2/P4moq1renXmk6vcabfwtDc2shjkRgRgj69j1Hsaq19KfAbBX01+wT4As3Nx498QaU11BKz2OlBo9wVgP3suPxCA/wC/6V85eHNLvdc8QWOi6dEZbzUbmO2t0H8UjsFUfmRX6cfD/wCH"
    . "x8IeEtJ8N6eyNaaXbLEHzjc3Vmx6sxLH3JrzcyxUaNNRvqz2MmownX9pU2j+Z5L400htH1VoyoEcmXiUnJVfQ1m6HGiXzSzlQgXgZ617R438CpriKWuPImj6PsyCK4HxF8N9Q0+Bp4blLlEUlgq4YY6cd6jAZhTa"
    . "V9z38TR9tC0GYsiQTybLdgMngGtvSdIgWMFgHkx83tWH4SsZXvys0MvlhcgspAJHvXpfg+30trAxxhPtIYl2Zst9K9DG5tBU7RueXHLKqlrsZOj2kkF072astwse2DHBVnO3cPQgE49yKp/tAzw2txYeCrFgLbSE"
    . "SJwnRpSu6Rvry3Ndn4Qt3l8fRRSxgRf2lAmSeCEi83+YH5V5b4tuG1Pxpeag5JN1dXEvPu3H6Gvy7i3HSp4fmfxVG/8AwGK0X5GTo8tTlfQp+NLybUm0m0c/6PpGmxwQJjgM43ufryB+FXPCviI6T4U1+1tJily1"
    . "nDZRgHlfMLM7fXDN+lZ0mHuEDk4feuT6r/8AWz+VUtTsJtNsnvfsM8T3kHngybT57jIG3aSemwYODXwlD2leMpPpa332NVRcotrocqzLI9w0QBS2by8Y6txx+o/Otiylk0n4danFG+JtZuUtGOefJjxJJ/305jB+"
    . "lQeJbZNPtGt7RJlMciLieFonMgRdxZWAI+bJqG+8yVBET+7hZgg9M9T+P9K9WpelLtr+Rz1abpyaZzN7HwQRivcP2d/EOmeH/hsdT8Q6nFYaRpryJE0xy91cOxdxGnV9o2KAO5avF9aMcWE6yt91OfzOO1Y08U7S"
    . "IzBnZTtQyLnGeyJzgE/ifevSw8eZc0tjH0PbfHHxIvfHFu0t3PN4Y8BpIy7Fk232tt3UEcgH+JhkDOOTha9R8CSXWnaDa21vpsenXjRLHYafHGM6XAR8rOO0rA/Kh5UfM3JxXi3wg8Gana6qPGXjQrZJaoP7OF+R"
    . "5kf+2sbcKR/DkcHnbnBqL4o/Gx4PO0PwU8kCSFlvNYdSZWz97yg3OTzl25Pbjmu+HvPRfPt/wTNx6ntkl9pNk94UuI5YdFAW5KtuD3DcrCp/iboWPckeuTZ1OylXSFhnQpKkZvLzvtd8BEJ9ef8Ax6vK/wBmrRNV"
    . "1pbTxLq8Jt9A00s+h6dK2ftk2fnu53PLgNyWPVsADCrj0D4qeJ7Szk0XwfaTGbU9f1SOW4f+N0jO92I/hUBSAPVh3Brs9lCEHJGXMYzSJZ+IlilIjhvoWkEjNhRJHjcPxQg/8BNcbrvi20sfD+ueGLW2067F7JGA"
    . "ZgY5LZyykQKSPmAwASdoXOMHGat/HfVzZeHdE1fTLxYZodZBgnC7xv8ALkGwj39TwMZNcTZw3Fnpl+t5d29tKziWSER+bHIQAQwZiGO7GTwMkGvYyijFU3W6vQ9jK8KqsvaT2W3qa+haNq194nmtbWyhujNbiS9i"
    . "s0/1EKHlmDY3cN2/LkV7F4H03w0trZ6X4d02a8ht7aQeIL6K4IVkZOY13fK5GQxG3ICjoTXDfCHWtP0jXrRzoK6mlwpt2gnQFmlYKCwzkA71I56g9gBXrnh62uzqMugQaf8AYY5POLqirESZUVSWGeflAGSByF65"
    . "wPappLU6c0lLn5Hta58pf8FBfh7EY0+IOm3TXT2062Go7lPmeTysEj/TbsyeSGjHGK+V6/UHxt4HsdS8P6z4dl0me5sb+zNrfyxPG4G1QEWNnILNg5AHKsoOa/MnXdOutI1q70q9jMdzZTvBMhGCGVip/UV6uGne"
    . "Nn0PmsRBKXMtmex/sD6JHf8Axzj124hEkXh61e6QMMqZm/dpn6BnYe6iv0Gl1m0g0yO7uG2iRchU+b+VfIX/AAT70Jbf4b6zr7LiTUdRFupI6pEgII/4FK4/Cvc5ZriFWjSVgp4IzxWuIyiljIxlLcrD4uVBNWOo"
    . "/wCEygbUJIbgKIiD5TBCefQ1Lp91czwme8sXiQn5COQR61w5vHSL7Pt+Rn3OV+83tmuh0PxTpdhYfZZLe5iXqfNffn/CuLG5R7KP+zwuelgsyvL95Kxp65b295pbr99WB2BGCkmvJ7fTfEWiai80VjcbcndxuBH1"
    . "Fd5f+L9NM2yCyV4vUfKfyxWrp2t6JPKkMEg/egYD+vpXBLD4nD023TbPUWOpVny8yMPwzrDJe2N9MDFIlypkUnB5RowT/wB9CvP3iIuLdyM5ZlP1K5/pXSajomu3eqagbeJ7eUK86yDlcIcgA+hI6+gNc8Z0uTb3"
    . "CAIs+RtP8Dqclf0cfhX5XxniqdfEU6VN6wTv5Nr/AIBzVY2m2M0HSRrHmxCVY5LVJpIpDkhJA+1c47YJB+tbXiRLeXw3pfnbopbCS3M6GN9qLlQ/zYxgYznPQV5z8Qf+FiaNeaNpXgG6jgufFE1xIbp49/2ZVcs/"
    . "Y9OD0zzxV7wZP+1NpHhbUfEOjtpfjfw/aXDwXkaqttcXGwYlMPALhTlScH5gcA4NelkuSSrYdSurO7/E9CNWGGoJSWr/AKRp/E23tdR8WxTQNHPBexSSqwIZS8cbg+2QUB/KuPurhY7VZ3UFHGSc88+2Oa6bwB4k"
    . "0D4oh9V8OILO9juGa90+ZBFLazlCjh0HGHQn514JQZAORXLmSSOytreKJpLmXEMUS8lnHB/LBrizDCShVUGurOXMKV5Rml8X/AEtp/CgQzaleay5I5hsrFVLe292/wDZTXTeHH1tyV8DeCtP0Fwm+TV9bkM89tH/"
    . "AH3ZgFjyOQAMn0xzSRWNl4L02K/1pxPqtzl41UA+SO+zPG7sXPAPTgYOB4m1nxLrWj+XKF0/RixfEknkwOfVmb5pT74OT+GOyjhVBL3by/BGTwnIuVK8/LZepQ+I/id3LWFlrd5rVzjFzrNz8oc9CtvEOI0/2jlj"
    . "6gVl/DPQ9Du79b7XSb2KBtwsUkEUchHTz53IVEz1AJY+lYmtIsdyi2l9FMnIl/cFQeONpJyefVRWFPb2wuG86ea4dWA2M5KoTyBtHA/Gu1QktZv7jzatOUXZn0J4t+NunaPY+Tps0OqXyKFjt7JDHYWu0YUbyAXC"
    . "+w+mK4Tw/wCJ77SFvviP4kuPtXiDVYGt9Dt3GCqnhp9v8MS9F9efXNedw3EVrMHaGKVk5VJeUHuw7j2PH1rV8GWEnjDxHcX+uX8q6ZZxfaNV1FzxHEvCxp23N91QOB2rSMZS1OOR2Ta7c6X4A8FWt3PF9p1XUp7p"
    . "vtB+UQsPJU57E4OD7n1q1plxF/xL5JtPu7uSWBobWC5K7FnDMZAqMc7RgAADHyjtXjXxr8WSa94ojeyT7LDAI4rC3RsfZo1+WFAexH3ifU5rt/Dk850CN7/U9ZudVtLpJJLlYMGHcoCyqMbWyWID/eYA9zX0eWQa"
    . "w9me9k1SThKKW3U9b8OatfaLazXWlXdrbXGl6mvlQG2M2wKRsAAwG+9jPQ9h0Nemad4lt/Elrp8If+0tY1C0kkvDuKyQFWxhQq43MzqvljJ4BY4FeGW2o6PHNL9qT7Rp93aloZHhbzJJv4kH8WN23lsEYxwK2vAv"
    . "ifV/D1xaXenpZ6ZeW8/kCW4YbxGwI3LGyYbKjGdwywzjg59OF1p0PRxWH9rHmXxI970a41zU9FW/KafBe2s7rewLbbnt/JC/uJCCNuVBcFQCQBya+EP23LCKD466hqcRtd2qFpp/sr7o/MV2QkHAzlVRs45LE17t"
    . "qet73/tWaS+v1kmnaeOMkF05CGU8bmDk53dhgDgivHP2m7aa58EaZezae1ube5LQNksGidQCc9hlY8LzwfauzDy99JHhY3Cxp0pXd3+R9GfscaSmn/s3eHEKqZLtZrpzjrvmcr/47trv9QtY3+RI1Uk/erJ/Zu0m"
    . "eD9n7wa3lMI5NFt5N3+8gb+tdVrVmqQgwqRxyc9a74zSmlGR58Y+5rEwNdstPtLKNYJPMuDy7qTgfSsGd0eYNOrPg8nPNblzavKQuTULeGtSmTdFAxHXJ4rvhVo0o2qz18znlCpUlenE50vHNqH/ADyhLenat/w5"
    . "YWgvDdK26KNdysR0NVoPD05vhDLwR1X1rq9E8Mumr2gaUmBW3NH2IHOPpnFeVm+Y0KNGTU9EjrwtCorzlHYs+KbhvDXgRpnYf2jqQCBj1QEcAfRT+bV88p4igbW72wadLZL+fGnSEcLcKDjPs23P5+tet/GWa68R"
    . "+PbTw1auyqkcpZwcbFSPe7fhlR9cV5D+z5pEfiH9oTw5YSwrLa2NjfajcqRkFRGIVz/wKX9K/Actpf2rjalaa1qXfole35HdObU4xPW/A3i238P+E9QW+eGy1ldHvn0l5CMeZ5JlQxsfUhlHfKkda8903Qviv4b+"
    . "EfhXWvAsmoeIHvIvLvdPjdfLtVkXBYKeGy2dxPOTmvoLT/Aek21nPpdxawahpUpJSzvIRMkeTnHzZyAeR3GTVTW9A8F+F/DzmTThpmncidrSWWERpjLMQjA8AHpzX21GnWp4WlRho4t+juenCvacnHW9vwR5D+zl"
    . "4B1PT/i34n1fxFoH2J7hYtOeRAPluUiWRmBH3kZJF+b+9GPU11mgfCVrL4g3es3Zils4LkT2sW7HmBlkLr/s/vCh+n0r0jwZplvY6JbW2nWVzYabbIRaQ3M5kmlU875CSSM9gST6nsNC9yEPNehVoU+dXV2tDOFa"
    . "dZuT66nll/8ADU3etzeINQEOoaxdEbTK+y2skAwkcS88KP1yScmvL/iD4c/s7WZgsen39/ExV5rpJp9p9BxwB6KK+j7mTb9K8p/aBuNe0nwfqOvf2J4XTR7SPMl/e2rzOGY7VQKCu52YgAZ6nrWlKhzz909KGIWH"
    . "h7yujwi7h1vzZH/4Srw5pCscPHaIYefUiT5t3vXJazZWJtbpjr8tzfNna8UG+KRuxMhIyv6ivT9a/Zy1e78CP4lu/jlpUPip4Ddy6NaWUdzpkSAZ8sIhZgQMAyAEZ9eteTeB/F+n6T4hTwv8VfD32K5lz9k1LS7V"
    . "JYpyOnHUc9+R6gV11cDraLTf9dDzp16eIXM4uK7u7X52K7Wi6jOkFpYGUKR+5hBmP1Pr364FWNd1q8lsV0Czgis9Ls33GGOTe91PjBklYcMR0GOB0HrV/wAc+JrWWUQ6YyWUEaNHJMGETTIf4ccYXv656YHXhNY1"
    . "6wjsnS3cTHGMpkIo9z/Qda8yVNOSjD3vPoePjVShLlg+Z9+nyK/hiwfWfHCxRWsV8oLs6yvhWwMF/fBwFB4PGeK9QC6clqYLVri4kYKY5BPJ5kKrxiTbnATB428BcjNeP+FNStrTxPYXV3OLeJpijSFtmzcCu76A"
    . "kEj0Fez+H7ySTUI7eK8tEV7VfPkii3KoQY2Bi3cZPofoDXvYeLVHQ9/hyUfYtdbna+GPB+s6ro6avpmg2s/211htGMjr5UigMzLgYY4UemT1GKs6X4J8ea14wuNMns5ZZYY3We3nv0ihZeSi7lyCvU7RySD2GRof"
    . "DTW9M0/wdpVlZ+NNTsbq3eSe+sfLjzCSMM29lyQVIIAyfQGu002CTHiRbbTP7Xe3ME6XOoMwluAFWTytpC5jAXrwGLkAd66oQTR14utODk0vQ8h1PSPFWlzz3114Zlh07SpcXl9bRpLbna23aCcrISzlgV3dgec1"
    . "zXinwwNT+C3irVN8sr2lvFcJK6kbUEykdDg7gepz0ru/jgdfsp7W5vdWjvIbu5NythBI/lEMvmoYwcRhQPl24HOMHFea6prF1pfgHV9MtLvyob7R5fMg3s5ZSv3SmcfLyAT90Mcdq9XCU043R4eNblSdz7O/ZbuU"
    . "vP2cPBRYZA0K2i5/2Ywv9K62809XhZex7GvNf2DtQj1X9lvwxKAPMtUntZcdjHPIB/47tP416ze7wrbRk44HrXg1asqeIcI9yaSjKlFvsclcRJpriaRAwB9OcU2616K4tZI7NwsoGRu4/Cl1mSSWRmk4LcbfSs+z"
    . "tUUljEvPUmvXdCnKmp1NZI5o1pxk4wdkRWNxeQ3LXdxasWPG4ciuu0WVPJuNQdeIYen15/pVLTzZPGIl+bI5z2qe7ST+xZbaxK+bdSMEyMrHtVV3t/sgsfqcAV8VxZXlUwNVRjZ2t8nodbh7OklzXTaPNdU+0W1n"
    . "4h1yEq1/fRjTLWYDPkq5JmYf7TyFlHtHmqH7Fuj2kvxU8Z6vEMrpemWWk2p7bGaSRz9SUWr/AMZruDQdJt/D+k5ZrVAMn70lxIMAt/tY59hVL9iS9hsvHvizRfMV2u7S3uUcfxmF3jbH4SIa+H4PqKWKlLo00vl/"
    . "wDirSXtkj6JeNR0FYvjbQ49c0CXT2Kgv0LdPQg+xBNbjc96pazfWOl2D32pXsFnaxlQ89xIEjUswVcseBkkD8a+9UFJWZ0U5yi00N2lF2YACgAYPtVK+XOB2q/KQeQQQe4NUrvr+FVbU66Ji6gvWvNf2lPD2reNv"
    . "hxpvhu0torqzsdfttS1C0Mmx723iLExLngtkggEgHGK9PvwOaxr9QDk9M81tBSSdtLnf7k0lPofPfjb4I6zr3j1PFfwg8Wafo+gXUYh1CzVGi+xYADo0S4IPBypxnJ+teTS+Hj4r8Y67petQLqmk+CbaeLVdR007"
    . "43mlXZCI3XnfwzYHQjBr6Y+Jfgew1zVI9V067utL1S3nSeO7t3K+eUIKrMgOHTIGR39aZfaR4d0/wne2dzplhbWFxcyX17HZwfZlnuZDlpMIc7yTgc8DAGBV5fh5UJKU581tErfm+oVKdepH2d/de580fAxLHw78"
    . "Fbp/iJoT2t9DcFdCW4Cfa7uI5JZ4yCVRf7xwDnArzX4q+Nf7Vuks7WGJYYmzHbQLhQf7zYHJ/wAgCtf476/4V/tO50zwxZyyzmUie7a8kmSI5x5aEt+8ftuOQPftg+GNIh0qxLyhPtEnzSuf4fbJ9O5r0XTlKXNL"
    . "bsjwMVOaXsFK8V2OfttKv5IZdQ1E/Z4o0LkyD5mA7BewrpvCnxMa0bTLS80S1FpaIFYwny9vzH5wMcDnkVX1m9hYKrRtcDIaK2X7857Ej+7n86dFY3MkLRyNB/aOoYhUykLGhPRMnoo5yfqa6U0lYjC1qtKaVJ6s"
    . "9b8NeJp4rRJtPZJ7iK6aaymhdWCFdrLtBOeNwwSACBjPBFbniT4ieLdVS8j/ALTW0W7tY7d4rA7DNgsUDkjcoBLA4POQM8V88X+u69DdafYrefZBDGUVLXjCliNu/q3Tj0zx617h8ONKdPhhby6j4H1XVLwSzW93"
    . "qctw6vDOjZEIU/6tVGMk5JIP1pupCmryZ7v1+NWTTWqMDV9QaF5bWTU53kRkWCMEhUHcKp6gEgBc9M1na811beF9SNnZb7SW1KXTkSF7ZsHGf7u4lxg45zWzrPh/WpPiBa6cmj3Ntp91cRyWV9I8khitcDO4gFOM"
    . "kFsYHSnfEzSpdB8E6vLE8c+nzLtJtr4P50zOoVpdhwQu5yFIA3bT2rXD4+j7WMU9zkxdOdSjOcVoj33/AIJY+IkvPhHr/ht5MzaRqwuACekU8Y2j/vqGQ/jX0wl1bR3aPMpdVbJUd6/Pb/gnZ4sTQPjm+i3Exjg8"
    . "RWL2yc4HnofMTP4LIo92FfdLu4lxuPJq5ZbGdR1rnjUsXamqdhfHU9ubpvscSRRsoI2ryc+9ci7yGYKXYJnnFdZdWgnUFj0HpWde6bGZVhgUPOwyq5wAB1Zj2Uev4DJ4rppYyjTp8j3FOhUvzdCvo8V1Lfi1sMyy"
    . "y9AeijuSewHc10tw1vo+nlt4kCZYsePOcclj6IvOB+PU07S7WDSNPaGMtJLKdk8gGHmYf8s1H8IHf078njzz4r+LYLe7OkRutzOADdJG+AcciLP8KKcFj34HXivx/j3Nniaiy7D7vWXkvP1/I6qdRqHNLZbHnnxb"
    . "v7vUNWENiDPqV0JZokPGxSPmmb0GOB+Qrk/gl4lTwn4/0LxE8jLBHL5V6w7wy/JIT644b/gFdJ4WvdvivV7PUJEk1C6k3/aCu0yx44VR2VR0Ufzrz/xFZf2Vq81m+TBOPOhJHGDkMn4MGrwMrr/VpqEFrCzv/Muv"
    . "yPOqzd+fqffDEY+VgwPIIPBHqKxfG1hZavoUulaisTQXDIcTKGUsjB1yp4b5lHHeuN/ZZ8W/8JR8J7aG4nMt/oZFhdFj8zKo/dOfqmB9VNdX430Vdd0kWwkEU8bh4ZDnCn3x7V+lRn7iqU9b6o9jDqFS3M9GJ4et"
    . "pLJ721htre30pJFOmxRNzGpUF024G1Q+SoyeD2xiprtsmmaRbPp2kQWcly9w0KbTK45am3LdTW0FKb5nudUYqCsileHOay73ofrWhctyazrvv9a640zRTsZN9AGBr55/aU1bXNa8PX1hpqajp9q1lKLWVQkRa4BA"
    . "DSs/3Y9u4fL8wJHNfRF5PaNeNYfbIRdbN5gWZRKq/wB7bnIHvivHfiq+kR+Koxr3ha+1SKM7oV1TUWjgl940UEPj/bP/AAEVsoNO6N41ZSi4dz4Q0231nSr5p7zw3fSvEMJJbBtquc4b5QR26VDqXibV5blIp557"
    . "cow2xywgYPYtkDP419H/ABs8Rt4S8N3viDRtJFlEk3kabaFlZLdpSf3j7eDgDAHvz1r5e1S9mvdQmvtT1A3l07mR5JZd29j/ADrvg+ZXaPDxeHjh2oqV2dz4LgaW1i1K4WNp/MZknBJeRskbyT0x0AHvXQf2hZar"
    . "diw1S0M0ETJKbmEAMMZGPc7h7cA81k+D73TILHbPdw3FvYRgSQwqySs/ZcH1PGffHetrS7OKTT5Z3lRdSuZzLJAFCRgbc/fJwAuAoHtWM17xKh7Kkqjestl5dzF8TaJPJrc1/ozxanb2yKpSIkSRcfxR9R1+nvXs"
    . "fgj4kanpvw3TwTcuZtPTZOLSUGOLzRychcMc5J68kCvA9KkaTxjDfaVdzht6SPMjFCrckhfYYx+Br0658Y6ZqbfZfFGlAyFSp1SyUJMjEfLuj4WTtkjB+tY14OSSauh06kVs7M9O1D4uax8QNN0Xwncz29tBo1tN"
    . "cbLeMxrcwthERwpwwB5x7ivNvj3dw2/hu006IDdNOGJ7ttX5j69StafgrwrNY+LZ9V0WS217T2sxbmeHJMC7Sf3iZDISQPyrgPjLerceKvsiRhBZx7GUMxG88n7xOONv5UYGlD26UVotT1atb2WVSbWsnb+vlcwP"
    . "DOrXmg+IrDW9Ok8u7066juYH9HRgw/UV+jngn4zfDvxV4WfXtO8QW6xWkCS6ik7CH+zy3aVpCoHOQCCc9s1+atetfsj/AAl8NfGXxleeFNW8ZXPh3U1txcacqWiTpeBcmRfmZcMowwAzkbjxt59nEOaheB85hpQU"
    . "rTPt/wAF/FP4feNNTfSfDPjnRrm8C8W0Mpad+OfLDhVbGMkjIHUmt3TvEPhSDUZNLTxRpUd2Dl4W1KNrydh6Lnd7btox0RR96vAp/wBgOaCeO40z4vSxTwOHikbRdrxsOhDLKCD9K5XVf2FPEMOtlbH4t+HX1Df5"
    . "ga5tZopt/XduDMQ2ec9a8atGpOlKMXyt7Pe3yO+UYVH8TfyPpjxT4g1KV20jwvbf8TMoI5ruWMiHSYz/AHlH/LTHKxZ3fxPgVwHjjwvb6R4ft76yMksltI39pXM5zLcxyDDSOf8AZYKcdAM14r4z/Zz+P8es/Z0+"
    . "LGl3l1aMFjRNZurRUOO3yBQT1J6k8kk10l/4X/bY0vwPBokmh2morFu3atZXdrdXlzEQMIxdsEDnnbuIPJrxMJw9gqeHq0/jnP4pPV3KrU0kubRPYseKbe7ubaHUrPcuo6edjhPvPt9PcdR6gkVjTavb+KYDaMsc"
    . "Woxgy2u44SfP34/bJGR6E1y0fiX4ofD+3c/EvwF4pMKRBUmOlMrOAeA0ijYcDOHzkdDkHiC38S+B/iBcSSeGdfXT9XiBme21GMQO2OpZSdre5Rs98V8hPIcVhJWqRbitpJXt5PrY8qrSlF6bHqH7LXi5vCnxct7K"
    . "4neGz1php97bzHDRSE/un9Dh/l9cOa+vJ2K5GDx7V+a3iPWXkt2uprj7d5HyG4s8zK7DogkUZJ9M4I9a9w/Zf+Ffxt8d+A18X+PvjT4s8MaVfoz6VpltMslysQJCySvICFXjheSRySM19fleFrKhy1NEu/md2AqO"
    . "C5ZI+qr2WKFPNuJUhTON0jhV/M1ka3rmj6fGWvdWsrdR3luFH9a4/wCENp4V8L+CYYvEV9d+LNcnkl85rtX1O5nAdgFiXacJtA6ADJOTXiw0VbHUjYyeF57bVIx5r295EI5IldmKcyHHQEZU4+U816U4ezipLU97"
    . "BUfrVV09u3me0+I/ib4V02JmWa81BsfKljatIX+h4FeceNvip4j1WzuLfRrH/hGLQITLqN1LHLdBMZJRBlI+M/MxYjsO9cTc6vpbTTR61LdWpjY7LYnYpXgA/Kw3g885IB4xXH/Gy0uZfh7cT6FfOtkrCS9tQ5cP"
    . "EDjKk5KjOCy5wR+sxqu57dbJZUMNOvy3cVe3U4e0+JN34a+Nlp458K2MF0tmktvML+RzNq8UmPMeaY5bccApnO3A45xXqHiP9q5b6wa2g+GkEiSD5k1HU1kjz/urHz+lfO0a75Hb/nnHk/mKjlz82CM46noPeksX"
    . "U2sj88ljazk5X3Oo8W/EfUNd1a6vJNA8OWdpcWktoLCCyLQoHXaXG9iTIOzcYPTFcNpWh6dwi2cWQpwzDcc/jWppel3OoS7YUwi/xNwFHqf8K9E8E+BBqM9tFbvGjRssiXExCIWyOWLdAO351z4nMVSi3KWnkQ6t"
    . "Ws1zO5454Et4brxNNqZgfyw+23ijXnfkBSw6DPOCeM1N4x8TiGea0i2SzwyjaYm3RRYI5Yj77Z49BXvP7UnwF8J+CL2G60Txwt1DrmLiTSbBRuhyMsd+cbN2QBjP5V5DqPg37L4fnghsBbxyLj5+ZeejNmvQhmeG"
    . "kou+9jWo/Z2RV8ERwWeg/apS27zGZiw+ZtwG0D1yM/nTrTUIp9alaV1BilEd18wKo2T5YU9xxyfX6VgLNrUenw6bDpjw3G14XvnB2Og+U7D046ZGevvVxPCOsafpcur6VF9o+yWrSX0DdTDwDJj2LDjr39a7Jzpq"
    . "dpPV7A5o6zwt4pPhvx6urWOpXls1tchS0Py+Y4TmNhnlQAxHvXP6/qV1rGuXmrXz77m+neeZsYyzMSeB061h6TBcyTG+uUeNXZ2iikyWBJ5Yk89sc+9aNd+HoqF5dWKtXnKCpPZahWn4N1/VfC3irT/EeiXTW2oa"
    . "ZcJcW0o/hZTnkdwehHcEisyiuk5T9a/gF8UfD/xO+HFj4q0y7gga4XZe2rthra4AG+NifQnIPdSp71S+K0Glx695v2a8WecK8kyY8mT6E98dcV+ff7Ifxo1D4P8Aj9pppZ5PDurbYdYtY1DHaPuyorZG9Mn6gsO4"
    . "I+/IPGXh7WNKj1LQJTq1rcR+ZHJCC0RUj7xJwi/lXzOdYilhIcs72ltoevl+MdGqqlr91ewQHQ5bNbi8uIlJG1WdxlgB055JAqxB401HTYYbfS7i0ks4V2KjYbbz0LZzXGX/AMQtKkuWtLK6NxdKSv2TR7VruXPp"
    . "+62qv4mvHPib8btTXxo/h3S4NcEhhCw20cwSaaTcQ26RCxUDGNqnPXJr5jLqsfrL9nKWvov8z0qWIeLqqm4q3nd/kfauk+J9GubCBrnV9NiuJIwZIvtaHaccjrzXEfFr4X/CXxrZy3fi7wP4ev4Y0Lm9a1SOUAAk"
    . "kTJtb9a+PNaufGh083PiTVdE0K0IOU1GVruRh7iRmJrd/Z8+JVh4S+IVtDq0N34n0jULcwD7PpCwR2jZBE0UTEeaAAQcLwDweoP18MSm0h1sjnRg53u+1rfhe/4G74v/AGLdAeWPxD8OdU1jw70ngs5L9NRgJ6gG"
    . "NgpPHbzGPpXq3wu+HXiaP4D6dot948udQuHQv5LWax2sH7wsYPLI8wqpBG12J6jpU994z0DxXA9x8Iro3lxbR+ZqI02NoFjRvuiRGCrvOG28Z49M1Y+GtvbTX2pRa7cavZSXFwbmG3vb1rb7XGQN0jBGCswbIOD0"
    . "wSOamdWNaTotadzhpUZQXO910JPhzq3hnw3pWrzavr+lw6rFqEyaqpaOExOuAI0iXnbgAgKDkk968N+NHijxN4m+LJ8Q6Vc21jowgi0u1tbqFjPjzCTM46AkucISMDGec1o/G/SvB03jOa48BXyJFbW0iXo0+ffb"
    . "i53jckTcgtjl1BwCB3JryLUpdJbwVc6Q1hrh8aS3ytDqIu82awtIApZBwCB7btwznFYTl7OPsorRH2GU5eqdKGNcZSlLZLRLzZ0BlvfDviyfU7jw/pPi9WtTDbRX6CNbVz1kQYKkkfKcjjsayPCmmeILzwdeadBJ"
    . "pcS3dpKYvPMhWNXBATAB6biBzW9rur3/AIe0QSa7aRXbRgF7i0ABbIyGKtjGfUEj2FYHnePfDH9mWXiPQU0uDVnMllNKodmQnd0B6gOODjr0rFLqfSVXho1Wm2p1Fbf5Hh01tdWby6c1uftSSlJY2dQE2EqFLE4G"
    . "SCT7Y9a6r4b/AA8v/Et6ENxaFwQWWW6SCIenzOQW/wCAg16bqnhrwlYQSa+dAa8+yq013C15IhuyTlmLg5Dc5z06jFavhvW/gldqE1HwTf2PT547h51P5Sbv0rgx9d04e4t+p+SZxlNXLcR7Ops9V6Gl4X/Zz1C4"
    . "t4zeeJ7K1jUZEOn2vn4+rMQp/I12ei/AXQrCZZr3XtbuyP7zRxgn8Fz+RrH0jTvgDfSIlpqN7ZSP0H226hAP48fnW7e/DXw42n+ZoWr+KnjbkLaztMje+dpFfN1a85afoeUpWNqf4Z+BEhQ3OlxSmAsVkuLpiQGO"
    . "T/EO/Ncl4u0H4JaRbyyapHp3mgZWOC8eSQn/AHVYk1yHiX4b+IXuJF0zQvEV1g/6698pFP4Eg/yrNvPhVrsUMmo+K9W03w5ZgbnkdlL/AEVF7/Q1VGUrpXK55PocP8SdU8OXEtvpvh3Sri306yLmxgupzK8ZY5cx"
    . "qciJWPJ5J9+1ZerbfDfgK5nv2UXWuOEVOjeTE2Tt9jJtH/AGrqL+38H+HtLufFht7ttD01vKtpJzi61q8P3VUdFUdcc7RyfSvE/Fuuaj4k8QTavqcoeWQCOKNBiO3iXhIkHZQPxJyTya+sy3BTxb5pN8q69/Ibbe"
    . "rIde1S/1rWbnVdUunuby7kMk8z9XY1Uoor7JK2hDdwooooAK9M+A/wAVF8HzjSvFFhc6/wCHQHaDTZL+SKG2mY58zauQVP8AEuOc5HPB8zornxWFo4qk6VZXTHGTi7o/Qrw/F/wk2hQwP4gsxpd3ErpofgeMJCYy"
    . "M4nuuuMdcla8S/aWj0nw34lA8G3GlWk5tUh+x29x9oaI7sFc93Jw3GR1rwzwh8Q/Ffh7w/L4dstbvo9EuZfMnsI52RGYjBIxyM8ZAODjmtfVL/QZ9NZ9KuJBO6DbN5W2SNvfJwo6jqSe1fFSyWrgcQpt3jfRpfmd"
    . "2FxMqdWM4uz8jqvCei3moa0Y4rtNd1mMeZe6veyGWz0weke7h3H948AjAHGa6rwVJYat4tttD8PfaNTS6ulimugd1xq0qnc5MhOEgQAs3OABzzgV5dK7yaRY+F9MgutL0+4Tzb2e4UxmfBAYITjzMnjjrkDpmvYv"
    . "2frS68M+JnlurCaTR7+3SzmS0smZrK3U79vm/d2u4XzcYyAOoBB9OpByi7H2lavGFJyjv3/yv26vqz3m00a08DXb6/4Dkt7KS7QS30t2zNb3iA871J+RAx+Ur82TxwcVw3xS13xv8adMXSrDQ7KC002RpEaMu8bT"
    . "bSu5pGGcYYgKq55JPasf4q/E7StUuJLK/wBd0zT7WPJSD7ejPnBC7kh8xhjsMcZPck1B8G/Hyw+HbS5sb+e40cqY7qGN/wB5CyjDBGI3IcjJHcdMGuOMcVQp26HmUVSqPTWSMbwr8MfGvw/tf7PstRs9RgJ865tp"
    . "YjFFC56urgkqT37dOM1U1LUItL8RXMPiO3t0TUAqhrbc7ROM8EEAkEc5A4xnpzXVfFf436N4b0Ev5UWnlhugSfDTynsY4Rk5/wBt8n6V8cfEzxhq/jjWzcXAmECszRRE5OT1Zj3Y104WjVqu89Edkc2q4GmqdKV0"
    . "um59CS+JrfxLr7+EV1fSngnVkiufMH2iZehUKTjdjAzjnnA4q3eeFNXilivdS1m9vI9LVvJW/uGeKKNRgjJyVGAPm9u9fL2keEPEupEGw0S8cA5DrEVAPru6fjmu30zwL8T7y2jtr3xBc29qjBhDc6k7oCOnyAsD"
    . "9DXoSwV/hZrR4kqOLdWipSWz7HvXgvVNK8bp/Z/2qx06NQA2n37nzL9e6ZGAEbuQS3bAqfXfg9cGct4cnjgbOTp93ISUH+wx+bH1z/vV4PoN3c3OoX+l6rFJaXukTiK4uY4yYQxJ2NnHG7HAP616/wCC9b1G806L"
    . "TL/XbnT7hgTGojF3aXAH8cSsdyn1ETnH90V83jKNZzcZ9Oh8njMXi8xrc1fWXT/gEd54D8Z2bFJ9CeTHBMUyMD+ZFQpovjLSAZ4LLVNOH/PSOfyR+e4Ct61j1zzAifGjT0iV8+TPcyxEYPTa5z+tTeOofAuueJ31"
    . "zxX46sp5mVV+xaLbgIdoA4xv64yenJry3hmpao8/6tNOzTTOTvfHXj6FTaJ4z1QE4AH2gOfpuB/rTDol+tmPFPxH165XTl+eKAyf6ReH+4HJO0HuRk49K2vH/j/wNohOpeEPh3a6biNY473WFMjOyjG6KJs5J68c"
    . "DvXg3j7xhrfi3VXvNXvppyT8odug9MdAPYcCvZy7KquIaa0j3/yKqUJUdJqzNf4ufEO98Y/Z9NjggtNH08j7HZwxhUhwCPl7gYPc5J5PtxNFFfbUKFOhTVOC0Ri5N7hRRRWwgooooAKKKKACprC6uLK7jurWUxyx"
    . "NuVh2P8AWoaKTSaswTa1R3Q+LXi5Y/3N3FZSBQPMsLOCGRuOpcJuB+hrHm1Lxr4qkadoNR1MMSDLdXEk4B+rHArnasaXf3um3qXdhdS208bBlkiYqQRXPPDRfw6HZRxVpL2quvxPSPh18CPi141bFhbWthCRuEtz"
    . "KsKY9iAc/hW1c/ArxL4KvJ4dQ1nV/Ob/AI+hor5U/wC8wbk/8Bqb4c/tR+PvDs0Z1W1sNdSNCoedPJmAxgfMny8e6mui0X9oXw1ekvq+n6jZTyEs7rtmTJ5J3Ag/+O1w16deC92Nz6DAVMrq1W6k+VW0vpr67HDL"
    . "4D8KCb7SiXVxjAuDeSs02R19M49KnFhY6Vpt3daLZxRXNuq+UfKXKso3Oc9xzt/GvW4/iR8HfEGjJHfajbNNGHZ/tBeFmftt3INpxgZDY9e9eZ/Eu88KWEV3p+ieI7HUIYpAiSrcK3mg4JPHUZJ6dcVMYzcbuLTO"
    . "+VbCxlyU5Jr1QnhbxF9tlSOS5MyzAY3n5kPof5V0YrzbULDQYtUmeLxhpqMtzlTGCyYODlWU5xknt2rXn8ZadpXytr1jqSDgeSJdx/EoB+ddFCpLl5WmcuPnSjJSUlr5o2rYS6R8VbW2tCkll4002VdRSS2V/Lnt"
    . "eh5/hMbJnPc+1aV14Fu7WMyeHb6IwznMunXw3wvj0yCAfTI47EV5x4s+INrPq+h6ho4ulk0m7eeRZECiVHQK0eQTwQOuOw4pmv8Axe8R3kIg06G305ASQ6DzJOfduP8Ax2uHE5fWrVuaK08zGjjMtWGcMT7zT0tv"
    . "byfTXzPQZNeTSbd4/E2mXWnBDtM/lrd2+fqW3Ae29vpXIeJPila2jPD4c0y0Min5bzydifUIQDn6n8DXmuq6hf6ndG51C8nupT1eaQsf1qtW9DJ6MHzVHzP8DhqZ9iYLkw82o+dm/vtp/Wpb1rU9Q1e/e91O7lup"
    . "36vI2cD0A6Aew4qpRRXrpKKstjw5SlJuUndsKKKKYgooooA//9k="
AZURITH_PIC() => ""
    . "/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAQCAwMDAgQDAwMEBAQEBQkGBQUFBQsICAYJDQsNDQ0LDAwOEBQRDg8TDwwMEhgSExUWFxcXDhEZGxkWGhQWFxb/2wBDAQQEBAUFBQoGBgoWDwwPFhYWFhYWFhYWFhYW"
    . "FhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhb/wAARCADAAMADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIh"
    . "MUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXG"
    . "x8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAV"
    . "YnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq"
    . "8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD5JRamQUBaeq1+kHz49KmjpiCpUFAEsdTR1FGKnjFAEsdTR1ElTRikBNHU0dQx1PHQBLHU8ZqGOp46AJozU0dQx1NHSAmjqeM1DHU0dAE0ZqeM1DHU0dAE0dToahSpkoAm"
    . "Q1MhqFKnjoAmjNTxk5FQR1PH1FAHzuFp6rTwlOVaoBEWpUFCrUiLQAqCpkFNQVKgpAPjFTRio0FTRigCSMVNGKjjFTRigCSMVPGKijFTRikBLHU0dRRip4xQBLHU0dRRipoxQBNHU0dRR1MlAEqVNHUUdTR0ATR1"
    . "NHUUdTJQBLHU8XUVDHU8fUUAeBhaULUoSlC1QDFWpFWnKtPVaQCItSotCrUiLQAqCpUFIi1KgoAcgqZBTEFTIKQDkFTIKZGKmQUASRipoxUcYqaMUASRipkFRxipkFAEkYqdBUSCpkFAEqCpkFRIKmjFAEqCpo6i"
    . "QVPGKAJY6mi6iooxU0Y5FAHhoSnBKl20oSmBGFpyrUgWnKtADVWpEWlVakRaAERalRaEWpEWkAqLUqLSItSotADkFSoKagqZBQA5BUqCmoKlQUASIKmQVGgqZBQBIgqVBTEFTIKAHoKmjFRoKmQUASRipkFRoKmQ"
    . "UASoKmjHIqNBU0Y5FAHi2ylCVNspQlMCIJTgtSBKcFoAYq09Vp6rT1WkA1VqRFpVWpEWgBEWpUWhFqVFoAEFSotIi1Ki0AKi1MgpqLUyLQAqCpkFIkbmEyiNzGG2F9p2hvTPTPtUiCgB6CpUFNjGeRWppOiapqGm"
    . "X+oWdnJJa6ZAJ7uXosaF1TPPX5nXgZIzmk2luFimgqZBTEFTIKYD0FTIKYgqVBQBIgqaMcio0FTRjkUAeP7KUJU2ygJQBEEpwWpQlbPw78NXnjHx7pPhPTTi71a6SBSOfKU8vIR6KoZvwpSkopt7IaV3ZHdfs9fA"
    . "Hxd8V7C51WyubfSNIgLRx393GzC4lHVI1GCQO7ZwOnJyBx/xW8Da18PPHd54U15YzdWm1lmhyYriNhlZEJAODyPYgjtX05+218VH+Cngvwx8MfhpMthqMUUc7eWATBaxHCK3vK6nPcgN61V/bBsrH4ofs6eF/jPp"
    . "FvsubSGNL5QOUhlO10b/AK5zcf8AAmryKGNryqRnNWpzbS7rtf1OqdGCi4x+Jbnycq09Vro/hdp/hTUfGNraeM9Tv9P0uVwrSWSR72YsAAzyELEnJJc5wB0719I6ZZfsZacI9NluYdQumwm5pb+4dm/2WQbTz3UY"
    . "ruxGLVF25JS9FcxhS51e6XqfJ6LU9tBNMzLDDJKURpHCIW2oOSxx0A7noK+vfin+zb8Lrn4Zaj4x8IXGq6R9k06a+hUvJJFKqIz7WjmG9c7cdQR71jfsyaXp9t+xT458QzwxtcyQ6oBIyjdEn2VEKg+h21z/ANp0"
    . "pUvaQT3Ss9NWX9Wkpcr7XPl1Fq++lajFolvrMllMun3U8lvBdFf3ckiAF0B9QGH+c1n2Mqz2EdwmQskYYZ6gYr6U/ajhsPDv7GXw3tRp8Nvc3dxan5UClXe2d3kOOpOBn1zXVWr+znCFvidjOEOaMn2PnlbacTRx"
    . "eRL5koDRp5Z3SAjIKjqQR0x1qe5tLqzn8i8tbi2lxny54mjbHrhgDX2vBH4C+FnwV0/4sS6PGbqw8OQQ2O9y7okv7xYVZiT9+Qjd1C8dBivmr4yftI6b8WfBMOh6v4aOn6zbXqS2N5akPC4IKsjbhvXORjBOSBmu"
    . "bD42pXn7lP3U7N3/AENKlGMFrLUueIP2hNM8Ofs2aX8N7DSkhv545YNSuDaI6PFuPzIvO52BXLsAQQcZOCLP7F/gvSPiB8S5I9XtUu9Js9LknmglUjeXwie4ILFvqtdh+2p4X8E+G/gV4EtotF023upr+3K3UUCr"
    . "JO62pU7mAy27IJzwSMmvTv2NPE3hPUfhpImn6JHYanoNnFBq12LSKNrrCsQ29OXHB+9zmuOriIwwU6tCLXM3r89/8jWNNusozex8t/G6fQ3+OHiuy0BbWK1s9SaJbe2AVItoCkADgDcrdK9k+G8Edp+wL401aaLz"
    . "Hht9SkiDHjCrGcf99RiuC+J/xt+BfiXwbq9h4R+HsOj6hqd2s51Ke1ht5Wl3ZMp8slmJ3MOTg7iTXvX7IWj6R4p/Zdk8P6zapeabe3V3b3cDMQs0bPkqSDnBB/KqxlWccJCU4tWlHffQVKKdVpO90z4806eO6tIZ"
    . "0Zf3savgHOMgGriCvqXwxr/wV+L2va18KbDw/Y6feaVC5sri0t4k+SMhN8LIAQVJHyngj2r5r8R6Rd6D4kv9EvgPtOnXUltLgcEqxGR7Hr+NehhsX7aTjKLjJa2fZ9TCpS5EmndFNBUyCmIKmQV1mQ9BU0Y5FMQV"
    . "NGORQB5MEpdtTbKNtAEQWvs//gnBPaTfC3VWutHhiOj6i5TVZUjBbem50VtoYBVxklj9/AwBivjYLXtun/GfQvCf7JVx8OfDy3aa9qlpIt3c+SVQSzzMJcN/swAAHuWGPumuDMaM69FU4LVtfLzN8PNQnzPoj0Lx"
    . "r4k/ZG+M3id9X8QalNputDan9oSedZyTqnyqN3KMAOmR0r0D4TeE/hwfhv4l+FHhHxxH4jsdVs5bqKB7hJns1lGzO5ABjeFYZ5BzXwFa6VE9qpbcrEcY6Adq7z9nHxfcfCz4sWHiqNpJ7JQ0GoWyD5prd8bsDuwI"
    . "DD3XHesK+WNUnGlUlpsnrqtvQuGJvO8orXqb/wCz98FNc+Jfi3VNFmvl0eDQsx6pcvFveOTcV8tUyMtlW5PAA717xrmvfCH9miwXTPDXgu+1zXgga51B7ZmctjOZbplIB77EBx6CvKdS+P2oeDvjJ4817wDb6Jfa"
    . "fr17HKsrxSlJVVPlcAlSGJZtwI+8DitDw/8AtneN4QY9b8KaBfRlsgQ+bCV9uSw/SoxFDGYiSk43hZe7e3TqOnOjTVk9e9rnnvx//aQ+IfxOik0OO7GjaNN8sum6cpRpx6SSE73HqBtU9wa94/YhgHi39k/xj8PT"
    . "MBqMguoSHboLm3Cox9twb8q4T4i/tKeFPGXhhtIvvhPpTGRt26S7ZNj8hWDRqrcZPGa80+G3jjxT8P8AXR4g8IX6xXYTZJHIu+G6jzkxyL3HoRgg9CK2nhZVcL7ONP2bTTWqeq80SqqjU5nLmLHw0+FvjLWPGWm+"
    . "B7nw9qNneiVIL/zrZ1W1QHEjsxGNoGcHPPGM5Fenf8FKtetrjx54O+H2myZh0O2NzcQoeIy+EjB9xGjH6N71Ndftq+K5dHkt18H6ZZ35XaJ1meREb1CHH5E/nXgMl9qvibxhe+KtcuZbm8vZDJJNKcs7Hj8gOOOK"
    . "0pUsTVrxrV4qKinZXvdvqTKVOMHCDvc+ofjPBP4w/wCCbmlXVnMC2kJaNcrnkiGXyGH4ZB+gr5t8O+HrG61LTdK+yK4lu4YgQPnJMijORzmvT9O+NOmeHf2XtT+GVz4evb251RLqJLtZkSKEyksrEHLHaecYrzrQ"
    . "r24tLmz1O0k8u5geO4hkAB2OpDA4PuKeDpVKUakWrLmbXoxVpxk4vyVz2z/gpfqfmeO/h94QiH7qxt5L5lH+0yxp+Qjf866L9gJ4riLxjpRIaaa0jdYc4LqQyn9cD8a+efiN4x8S/ET4r/2/4nuFnmtLUQQCOERx"
    . "QJzhVA7EljySck1e8MeIPEPhbVBrPhbU5dP1OFSIpUwQ3fa6nhlOBkEYqPqMvqKw9/et+N7le2Xt/adDDX4Vax4c0dJ/FvhHVNOcTNCz3kDxx7snCg/dOQOMHkV9efsxai3hz9jvX9aBEQsF1K5iPQDZHxj8VrwL"
    . "xH+098SNf8JT+GfEdvYKLkGK5nt7ELIyEYIwxIXIJ5UZ9MVPrHxtm0r9mW6+GVt4fRU1S3lt11AXBVwJHLuzRleuCV6+lTiqGKxFGMJxV+ZbPp31ClOnTm3F9DJ/YMt0034zeGdXlX/Sr24mhaQnB2vG4I98muq/"
    . "amgW2/aV8UWUYJ8z7JdKoGSTLAoI/wC+lP51x3wV1KHwv4i8NazcxyPDplxBcTJFjeyg5YDPfBNXvCvxH1O6/aS1n4i63pltq5FyQlrdIFRIlJESqQMB0TGGweefet50p/WnWirrlt6u+hEZR9koPudJ41+Evi3w"
    . "n4EsvFmrJaLaXhQPCkpM1sXB2hwQB+ROCa4xBXZftK/tNP480Sz8LaD4eW0tPtMc99cXM3mMxU8Rx4AwvOSx5PQDueRVcGtMK8Q6d66tK/4Cq+zUvceg5BU0Y5FMQVNGORXQZnlu2l21Nto20ARBabLAkuNwPGcV"
    . "YC0oWgCMJ2pwWpAtOC0AQQ26Ru7KPvnJGOlS+UhGCike4qRVp6rRcCAWluTkwp+VTxRqihUUKB0AGBT1WnqtAETW8UjZeJGPqVBqdEAGAAAOgFOVaeq0ARXFrDcxhJ4w6g5AJ71PBEscaoihVUYAHYU5VqRVoAEW"
    . "pUWhVqRFoAAgOCQDjpkUs9rb3KhbiGOUDoHXOKkRakRaAFjUAAAYAHFLZ20Vv5nlLt82QyPz1Y9TT0WpUWgCpHpGmi8F0LKES7t27b39cdM1pIOaagqVFoAcgqaMcimoKljHIoA80C0u2pttG2gCELTgtShaULQB"
    . "EFpwWpAtOC0ARhaeq08LTwtADFWnqtOVaeq0ANVakVaVVqRVoAaq1Iq0qrUirQAirUqLQq1Ii0ACLUqLQq1Iq0AKi1Ii0ItSItACoKlRaRBUqLQAqCpoxyKagqaMcigDznbRtqbbRtoAiC0oWpQtKFoAiC04LUoW"
    . "lC0ARhacFqQLTgtADFWnqtPVacq0ANVaeq05VqRVoAaq09VpyrUirQA1VqRVpVWpFWgAVakVaFWpEWgARalRaFWpEWgBUWpEWhFqVBQAIKmjHIpqipoxyKAPPdtLtqbbRsoAi20BamC0oWgCILShalC04LQBEFpw"
    . "WpAtOC0AMC05VqQLTgtADFWnqtPVaeq0AMVakVacq09VoARVp6rTlWnqtACKtSKtKq1Iq0ACrUiLQq1Ki0AIq1Ki0KtSItAAgqaNeRSKtSxryKAOC20u2pttG2gCELSham20oWgCELTgtShaULQBEFpwWpQtKFoA"
    . "YFpwWnhaeFoAYq05Vp6rT1WgBirUirTlWnqtADVWpFWlVakVaAGqtSKtKq1Iq0AIq1Iq0qrUirQAirUqLQq1Iq0ACLUsa/MKFWpY15H1oA//2Q=="

; ===================== counting hits, changing the server =====================

; A small hit makes the health bar pop up nearly full, and a second later it is healed and hides
; again. A bigger one makes it drop. Both count as one hit. This only counts: what a hard hit does
; to the fishing is up to Hurt() and WatchWalk().
WatchHits() {
    global hits, wasOut, lastHit
    static emptyAt := 0, looks := 0
    if !running || reeling || hopping || !WinActive(WIN)
        return
    WinGetClientPos , , &w, , WIN
    s := Snap(w - 150, 8, 140, 22), h := ReadHealth(s.bits, s.w), px := h = "" ? "" : h = 0 ? 0 : BarPixels(s.bits, s.w)
    Free(s)
    if px != 0 || px = ""
        looks := 0
    else if ++looks = 1
        emptyAt := A_TickCount
    else if !wasOut && looks >= 3 && A_TickCount - emptyAt >= 300
        wasOut := true, Log_("the health bar is empty: knocked out")
    if CountHit(px, A_TickCount) {
        hits += 1, lastHit := A_TickCount
        Log_("hit " hits (cfg.hop && cfg.hopHits ? " of " cfg.hopHits : "") " (health " (h = 1 || px >= 114 ? "nearly full" : Round(px / 1.2) "%") ")")
    }
}
; How long the filled part of the bar is, up to 120.
BarPixels(bits, w) {
    c := NumGet(bits + (10 * w + 18) * 4, "uint"), r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF, n := 0
    loop 120 {
        if !Alike(NumGet(bits + (10 * w + 17 + A_Index) * 4, "uint"), r, g, b)
            break
        n := A_Index
    }
    return n
}
; True if this look at the bar shows a new hit. px = its length, 0 = empty (out), "" = no bar.
CountHit(px, now) {
    static base := "", known := false, none := 0, seen := 0, low := 0, quiet := 0, last := -9999
    if px = "reset" || px = 0 {             ; out: the bar of the new life isn't a hit
        base := "", known := false, none := 0, seen := 0, low := 0, quiet := px = 0 ? now + 3000 : 0
        return false
    }
    if now < quiet
        return false
    if px = "" {
        seen := 0, low := 0
        if ++none >= (base != "" && base >= 110 ? 1 : 2)     ; healed: it can be back a quarter of a second later
            base := "", known := true
        return false
    }
    none := 0
    if base = "" {
        if ++seen < 2 && px < 110           ; twice: one look alone can be a flash. Nothing else looks like a full bar
            return false
        base := px, seen := 0
        if !known {                         ; it was there already when the macro started
            known := true
            return false
        }
        last := now
        return true
    }
    if px > base - 2 {                      ; heals, or the edge flickers by a pixel
        base := Max(base, px), low := 0
        return false
    }
    if ++low < 2
        return false
    base := px, low := 0
    if now - last < 250                     ; still the same drop
        return false
    last := now
    return true
}
; Time to leave? Not without walking: in the new server it has to get to the lake by itself.
HopDue() => cfg.hop && AUTO_WALK && (cfg.hopOut && wasOut || cfg.hopHits > 0 && hits >= cfg.hopHits)
; The time for one server is up (0 = no limit).
TimeUp() => cfg.hopMin > 0 && AUTO_WALK && A_TickCount - serverAt >= cfg.hopMin * 60000

; What opens a private server, or "" if that is no link to one. Only the code is taken from the link,
; so nothing else in there can ever be opened. Links come in two kinds, from the website or as a deep link:
;   ...roblox.com/games/<place>/...?privateServerLinkCode=<code>    roblox://placeId=<place>&linkCode=<code>
;   ...roblox.com/share?code=<code>&type=Server                     roblox://navigation/share_links?code=<code>&type=Server
PrivateJoin(link) {
    link := Trim(link)
    if !RegExMatch(link, "i)^(https?://([\w-]+\.)?roblox\.com/|roblox://)")
        return ""
    if RegExMatch(link, "i)[?&/](?:privateServerLinkCode|linkCode)=([\w-]{8,100})(?=&|#|$)", &m) {
        if !RegExMatch(link, "i)(?:/games/|placeId=)(\d+)", &g) || g[1] != PLACE_ID      ; another game
            return ""
        return "roblox://placeId=" PLACE_ID "&linkCode=" m[1]
    }
    if RegExMatch(link, "i)(?:/share|/share-links|/share_links)\?") && RegExMatch(link, "i)[?&]type=Server(?=&|#|$)")
        && RegExMatch(link, "i)[?&]code=([\w-]{8,100})(?=&|#|$)", &m)
        return "roblox://navigation/share_links?code=" m[1] "&type=Server"
    return ""
}

; Leaves for another public server, the emptiest it can find, or joins the private one again.
; True once it is in the game there.
ServerHop(why := "") {
    global hopping := true, hits, wasOut
    static been := Map()
    ReleaseAll(), StopTrack()
    why := why != "" ? why : cfg.hopOut && wasOut ? "Knocked out" : HopDue() ? "Hit " hits " times" : cfg.hopMin (cfg.hopMin = 1 ? " minute is up" : " minutes are up"), ok := false
    mine := PrivateJoin(cfg.privLink)
    Log_(why ": changing the server")
    Notify(why (mine = "" ? ", changing the server" : ", joining the private server again"), 0xFAA61A)
    loop 3 {
        if !running
            break
        Hud_(why ": changing the server...")
        if mine != ""
            Log_("joining the private server"), to := mine
        else {
            id := PickServer(been), to := "roblox://placeId=" PLACE_ID (id = "" ? "" : "&gameInstanceId=" id)
            if id != ""
                been[id] := true
        }
        try Run(to)
        catch {                         ; the message would show the private link
            Log_("couldn't open Roblox")
            break
        }
        if ok := Arrived()
            break
        Log_("that server didn't work" (A_Index < 3 ? ", trying " (mine = "" ? "another one" : "again") : ""))
    }
    global hp := "", hurtAt := 0, diedAt := 0, knocked := false, castPrint := 0, shifts := 0, walkedBack := false
    global sweeps := 0, everSeen := false, bitten := false, lineOut := false, auraMode := false, falseBites := 0
    Forget(), CountHit("reset", 0), hits := 0, wasOut := false, hopping := false
    global serverAt := A_TickCount
    if ok
        Log_("in the new server"), SetState("zoom", 1500)
    else if running
        StopRun("Couldn't change the server", true)
    return ok
}
; A server with few players, or "" to let Roblox choose. been = the ones it already left.
PickServer(been) {
    text := ServerList()
    if text != "" && (id := ChooseServer(text, been)) != ""
        return id
    Log_("no server list from Roblox, letting it choose")
    return ""
}
; Roblox's public list, the emptiest servers first. It refuses for a while when asked too often:
; then a list of the last ten minutes will do, or else it waits and asks again.
ServerList() {
    static last := "", lastAt := 0
    loop 4 {
        why := ""
        try {
            r := ComObject("WinHttp.WinHttpRequest.5.1")
            r.Open("GET", "https://games.roblox.com/v1/games/" PLACE_ID "/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100", true)
            r.SetTimeouts(5000, 5000, 5000, 8000)
            r.Send()
            if !r.WaitForResponse(10)
                why := "no answer"
            else if r.Status != 200
                why := "answer " r.Status
            else {
                last := r.ResponseText, lastAt := A_TickCount
                return last
            }
        } catch as e
            why := CleanError(e)
        if last != "" && A_TickCount - lastAt < 600000
            return last
        Log_("server list: " why)
        if A_Index < 4
            Sleep 8000
        if !running
            break
    }
    return ""
}
; One with at most cfg.hopMax players. If there is none, one of the emptiest there are.
ChooseServer(text, been) {
    fits := [], rest := [], at := 1
    while at := RegExMatch(text, '"id":"([0-9a-fA-F-]{36})","maxPlayers":(\d+),"playing":(\d+)', &m, at) {
        at += m.Len
        if been.Has(m[1]) || m[3] < 1 || m[3] > m[2] - 2
            continue
        k := {id: m[1], n: Integer(m[3]), max: m[2]}
        if k.n <= cfg.hopMax
            fits.Push(k)
        else if !rest.Length || k.n < rest[1].n
            rest := [k]
        else if k.n = rest[1].n
            rest.Push(k)
    }
    list := fits.Length ? fits : rest
    if !list.Length
        return ""
    k := list[Random(1, list.Length)]
    Log_("going to a server with " k.n " of " k.max " players" (fits.Length ? "" : ", none has " cfg.hopMax " or fewer"))
    return k.id
}
; The gingerbread count only shows in the game, not while it loads.
Arrived() {
    away := false, seen := 0, start := A_TickCount
    while running && A_TickCount - start < 120000 {
        Sleep 1000
        if WinExist(WIN) && !WinActive(WIN)
            try WinActivate WIN
        there := WinActive(WIN) && !ViewBlack() && ReadGold() != ""
        if !there
            away := true, seen := 0
        else if away && ++seen >= 3
            return true
        if away && A_TickCount - start > 45000 && WinActive(WIN) && !ViewBlack()    ; the number can't be read
            return true
        if !away && A_TickCount - start > 40000         ; it never left
            return false
    }
    return false
}
; ===================== preferences =====================

; Every choice is saved the moment it is changed.
BuildPrefs(g, p) {
    small := (text, opts) => (g.SetFont("s9 c98A0AE"), Put(p, "Text", opts, text), g.SetFont("s10 cE6E8EC"))
    tick := (key, y, text, x := 16) => ui.%key% := PrefBox(p, key, x, y, text)
    small("GETTING TO THE LAKE", "x16 y58 w408 h18")
    tick("autoWalk", 78, "Walk to the lake by itself")
    tick("dash", 102, "Use dashes on the way (faster)")
    tick("showPath", 126, "Show the path on screen (recordings don't show it)")
    small("CHANGING THE SERVER", "x16 y156 w408 h18")
    tick("hop", 174, "When someone attacks me")
    tick("hopOut", 198, "right away when my health bar is empty", 40)
    Put(p, "Text", "x40 y225 w300 h20", "or after this many hits (0 = don't count)")
    ui.hopHits := Put(p, "Edit", "x354 y222 w70 h24 Number Limit4 Center Background1D212A -E0x200", cfg.hopHits)
    ui.hopHits.OnEvent("Change", (c, *) => SavePref("hopHits", Integer(ToNum(c.Value, 0))))
    Put(p, "Text", "x16 y251 w330 h20", "Every so many minutes (0 = never)")
    ui.hopMin := Put(p, "Edit", "x354 y248 w70 h24 Number Limit4 Center Background1D212A -E0x200", cfg.hopMin)
    ui.hopMin.OnEvent("Change", (c, *) => SavePref("hopMin", Integer(ToNum(c.Value, 0))))
    Put(p, "Text", "x16 y277 w330 h20", "Most players in the new public server (1 - 14)")
    ui.hopMax := Put(p, "Edit", "x354 y274 w70 h24 Number Limit2 Center Background1D212A -E0x200", cfg.hopMax)
    ui.hopMax.OnEvent("Change", (c, *) => c.Value = "" || SavePref("hopMax", Min(14, Max(1, Integer(ToNum(c.Value, 3))))))
    Put(p, "Text", "x16 y301 w408 h18", "My private server link (empty = public servers)")
    ui.privLink := Put(p, "Edit", "x16 y320 w408 h24 Password Background1D212A -E0x200", cfg.privLink)
    ui.privLink.OnEvent("Change", (c, *) => SaveLink(c.Value))
    g.SetFont("s9 c98A0AE")
    ui.privNote := Put(p, "Text", "x16 y346 w408 h18", LinkNote(cfg.privLink))
    g.SetFont("s10 cE6E8EC")
    tick("rejoin", 364, "Join again when Roblox closes or crashes")
    small("PRESENTS", "x16 y389 w408 h18")
    tick("openPresents", 406, "Open the present when a white fish is caught")
    Put(p, "Text", "x16 y435 w200 h20", "Free limited emote to take")
    names := ["I pick it myself"], pick := 1
    for e in Emotes() {
        names.Push(StrTitle(e))
        if e = cfg.emote
            pick := A_Index + 1
    }
    ui.emote := Put(p, "DropDownList", "x224 y431 w200 r12 Background1D212A Choose" pick, names)
    DllCall("uxtheme\SetWindowTheme", "ptr", ui.emote.Hwnd, "wstr", "DarkMode_CFD", "ptr", 0)
    ui.emote.OnEvent("Change", (c, *) => SavePref("emote", c.Value = 1 ? "" : Emotes()[c.Value - 1]))
    tick("emotePing", 458, "Ping me on Discord when I get a limited emote")
    PrefsLook()
}
PrefBox(p, key, x, y, text) {
    c := Put(p, "Checkbox", "x" x " y" y " w" (424 - x) " h22" (cfg.%key% ? " Checked" : ""), text)
    c.OnEvent("Click", (c, *) => SavePref(key, c.Value))
    return c
}
; Only a link that works is kept. It lets anyone in, so it is never written to the log.
SaveLink(link) {
    link := Trim(link), good := PrivateJoin(link) != ""
    ui.privNote.Value := LinkNote(link)
    if good || link = ""
        SavePref("privLink", link)
    else if cfg.privLink != ""
        SavePref("privLink", "")
}
LinkNote(link) => link = "" ? "Every choice on this page is saved right away." : PrivateJoin(link) = ""
    ? "That is not a private server link of this game." : "It always joins this server again, not a public one. Saved."
SavePref(key, value) {
    global AUTO_WALK
    cfg.%key% := value, AUTO_WALK := cfg.autoWalk
    try DirCreate(DATADIR), IniWrite(value, INI, "preferences", key)
    catch as e
        Log_("couldn't save that choice: " e.Message)
    if !cfg.showPath
        LayerOff()
    PrefsLook()
}
; Greys out what has no effect right now.
PrefsLook() {
    ui.dash.Enabled := ui.showPath.Enabled := ui.hop.Enabled := ui.hopMin.Enabled := ui.privLink.Enabled := cfg.autoWalk
    ui.hopOut.Enabled := ui.hopHits.Enabled := cfg.autoWalk && cfg.hop
    ui.rejoin.Enabled := cfg.autoWalk, ui.hopMax.Enabled := cfg.autoWalk && (cfg.hop || cfg.rejoin || cfg.hopMin > 0) && cfg.privLink = ""
}
; Times that can differ from one computer or connection to the next. All in milliseconds.
Tuning() => [
    {key: "holdE", normal: HOLD_E_MS, min: 500, max: 4000, step: 100, name: "Throw the rod: press E for", tip: "Go up if it sometimes stands there without casting."},
    {key: "biteWait", normal: BITE_WAIT, min: 14000, max: 90000, step: 2000, name: "No fish yet: throw again after", tip: "Fish usually bite within 12 seconds."},
    {key: "rest", normal: AFTER_REEL, min: 600, max: 5000, step: 200, name: "Break between two fish", tip: "Go up if your game needs longer until you can fish again."},
    {key: "lead", normal: Round(LOOKAHEAD * 1000), min: 100, max: 600, step: 20, name: "Reeling: think ahead by", tip: "Go up if the zone shoots past the fish, down if it trails behind."},
    {key: "zoomOut", normal: ZOOM_OUT_MS, min: 50, max: 2000, step: 50, name: "Camera: zoom out for", tip: "Go up if your hair or hat covers the red ! above your head."}
]
BuildTuning(g, p) {
    g.SetFont("s9 c98A0AE")
    Put(p, "Text", "x16 y58 w408 h34", "The normal values work for most people. Change one at a time, and only if something goes wrong.")
    ui.tune := Map()
    for i, k in Tuning() {
        y := 98 + (i - 1) * 53
        g.SetFont("s10 cE6E8EC")
        Put(p, "Text", "x16 y" y " w260 h20", k.name)
        g.SetFont("s9 c98A0AE")
        Put(p, "Text", "x16 y" y + 19 " w262 h32", k.tip)
        g.SetFont("s10 cE6E8EC")
        Button_(g, 284, y + 4, 32, 30, "-", TuneBy.Bind(k, -1), "2A2F3A", p)
        ui.tune[k.key] := Put(p, "Text", "x320 y" y + 4 " w68 h30 +0x200 Center Background1D212A", TuneText(k))
        Button_(g, 392, y + 4, 32, 30, "+", TuneBy.Bind(k, 1), "2A2F3A", p)
    }
    Button_(g, 16, 368, 200, 32, "Back to the normal values", TuneReset, "2A2F3A", p)
    g.SetFont("s9 c98A0AE")
    Put(p, "Text", "x16 y412 w408 h18", "UPDATES")
    g.SetFont("s10 cE6E8EC")
    ui.dropOld := PrefBox(p, "dropOld", 16, 432, "Move the old version to the Recycle Bin after an update")
}
TuneText(k) => (k.step < 100 ? Format("{:.2f}", cfg.%k.key% / 1000) : Mod(k.step, 1000) ? Format("{:.1f}", cfg.%k.key% / 1000) : cfg.%k.key% // 1000) " s"
TuneBy(k, dir, *) => TuneSet(k, Min(k.max, Max(k.min, cfg.%k.key% + dir * k.step)))
TuneReset(*) {
    for k in Tuning()
        TuneSet(k, k.normal)
}
TuneSet(k, value) {
    cfg.%k.key% := value, ui.tune[k.key].Value := TuneText(k)
    try DirCreate(DATADIR), IniWrite(value, INI, "tuning", k.key)
    catch as e
        Log_("couldn't save that choice: " e.Message)
}
; The macro looks at the picture on the screen, so its own window must not be in front of the game.
ClearView() {
    static next := 0
    if A_TickCount < next
        return
    next := A_TickCount + 500
    if !DllCall("IsWindowVisible", "ptr", ui.g.Hwnd) || WinGetMinMax(ui.g) = -1
        return
    WinGetPos &x, &y, &w, &h, ui.g
    WinGetPos &gx, &gy, &gw, &gh, WIN
    if x + w <= gx || x >= gx + gw || y + h <= gy || y >= gy + gh
        return                          ; on another screen, say
    WinMinimize ui.g
    Log_("moved the macro's window out of the way (it is on the taskbar)")
    Sleep 400                           ; it fades out
}