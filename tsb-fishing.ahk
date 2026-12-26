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
;  It sets the camera zoom itself (holds I, then taps O twice).
;
;  Discord settings are saved in %AppData%\TSB fishing macro, not next to
;  this file, so sharing the macro does not share your webhook.
; ============================================================

; ---------- fishing settings ----------
ZOOM_IN_MS  := 2000    ; on start: hold I this long to zoom in...
ZOOM_OUT_TAPS := 2     ; ...then tap O this many times
HOLD_E_MS   := 1500    ; how long E is held to cast
BITE_WAIT   := 35000   ; no "!" for this long -> cast again
AFTER_REEL  := 1200    ; wait after a reel ends before looking for the prompt
STEP_MS     := 60      ; length of one small walking step
MAX_AWAY    := 3.4     ; prompt further away than this many steps: step towards it
BLIND_WAIT  := 25000   ; prompt hidden: how long to stand still and watch for a bite
MAX_SWEEPS  := 3       ; searches for a lost prompt before it stops walking and pings you
MIN_RED     := 25      ; red samples needed to count as "!" (at 1080p)
LOOKAHEAD   := 0.28    ; seconds of prediction while reeling (raise if it overshoots)
; Search areas, as fractions of the Roblox window
BITE_BOX := {x1: 0.44, y1: 0.30, x2: 0.56, y2: 0.56}
BAR_BOX  := {x1: 0.12, y1: 0.18, x2: 0.56, y2: 0.94}
GOLD_BOX := {x1: 0.86, y1: 0.905, x2: 0.947, y2: 0.965}   ; gingerbread number
; --------------------------------------

VERSION := "2.8"
UPDATE_URL := "https://raw.githubusercontent.com/AzurithFalls/The-Strongest-battlegrounds-Fishing-Macro/HEAD/"      ; folder with version.txt and the newest files, ending in /  (empty = no update check)
CREDIT := "Made by Azurith"  ; the license requires this to stay visible in the window
HELP_NAME := "azuriththefallen_."      ; who to DM about issues (shown on the Issues page)
WIN := "ahk_exe RobloxPlayerBeta.exe"
LOGFILE := A_ScriptDir "\tsb-fishing.log"
DATADIR := EnvGet("TSB_DATA") || A_AppData "\TSB fishing macro"
INI := DATADIR "\settings.ini"
CoordMode "Mouse", "Client"
SendMode "Event"
SetKeyDelay 30, 50
DllCall("winmm\timeBeginPeriod", "uint", 1)

running := false, state := "cast", stateUntil := 0, reeling := false, bitten := false
stepPx := 0.10, sweeps := 0, everSeen := false
hooked := 0, landed := 0, lost := 0, held := false
castAt := 0, nextLook := 0, still := 0
activeMs := 0, runFrom := 0, lastCatch := 0, quietFrom := 0, nextReport := 0
gold := "", goldTry := "", goldTries := 0, earned := 0
status := "Paused", logLines := [], hooks := [], upd := {req: 0, until: 0, ver: "", sum: ""}
tracing := false
for a in A_Args
    if a = "trace"
        tracing := true
try FileMove LOGFILE, A_ScriptDir "\tsb-fishing.previous.log", true

cfg := LoadSettings()
OnError HandleError
OnExit HandleExit
BuildUi()
Log_("TSB fishing macro " VERSION " ready")
SetTimer Tick, 10
SetTimer CheckUpdate, -2000
SetTimer(() => SetTimer(CheckUpdate, 21600000), -2100)
SetTimer Refresh, 500
SetTimer Watchdog, 5000
SetTimer PollHooks, 200
SetTimer IdleGold, 4000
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
    nextReport := A_TickCount + cfg.reportMin * 60000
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
    global hooked, castAt, nextLook, still, reeling
    if !running
        return
    if !WinActive(WIN) {        ; never click or type into another app
        Hud_(WinExist(WIN) ? "Waiting: click back into Roblox" : "Waiting: Roblox is closed")
        return
    }
    if state != "wait" && A_TickCount < stateUntil
        return
    if state = "zoom" {
        Hud_("Setting zoom...")
        Send "{i down}"
        Sleep ZOOM_IN_MS
        Send "{i up}"
        if !running
            return
        Sleep 150
        loop ZOOM_OUT_TAPS {
            Send "o"
            Sleep 150
        }
        Log_("zoom set")
        SetState("cast", 600)
    } else if state = "cast" {
        if !StartCast()
            return
        Log_("cast")
        castAt := nextLook := A_TickCount, still := 0
        SetState("wait", BITE_WAIT)
        if !bitten
            UpdateGold()        ; a bite takes seconds, so there is time to read it now
    } else {
        Hud_("Waiting for bite...")
        red := CountRed()
        if red >= MinRed() {
            WinGetClientPos , , &w, &h, WIN
            Click w * 0.5, h * 0.66
            reeling := true     ; keeps the window's timers out of the way
            hooked += 1
            Log_("bite " hooked " red=" red " -> clicked")
            Hud_("Reeling...")
            try
                Reel()
            finally
                reeling := false
            SetState("cast", AFTER_REEL)
        } else if A_TickCount > stateUntil {
            Log_("no bite, recasting")
            SetState("cast", 0)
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
    global bitten := false, sweeps, everSeen
    Hud_("Casting...")
    p := WaitPrompt(2000)
    if !p && !bitten && everSeen {      ; the reel pushes you back a bit: try one step
        Step("w")
        p := WaitPrompt(500)
        if !p && !bitten
            Step("s")
    }
    if p {
        everSeen := true, sweeps := 0
        if StepCloser(p) && HoldE()
            return true
        if !bitten {
            Log_("cast didn't start, trying again")
            return false
        }
    }
    if bitten
        return LineWasOut()
    UpdateGold()
    if sweeps < MAX_SWEEPS {
        Log_("prompt not visible, held E anyway, watching for a bite")
        HoldE()
    }
    if Watch(BLIND_WAIT)
        return bitten ? LineWasOut() : false
    if !running || !WinActive(WIN) || sweeps >= MAX_SWEEPS
        return false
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
    if ++sweeps >= MAX_SWEEPS {
        Log_("fishing spot lost: not walking any more, waiting for the prompt")
        Notify("Lost the fishing spot, please walk back to the lake", 0xED4245, true)
    }
    return false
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
Bite() {
    global bitten
    if !bitten && CountRed() >= MinRed()
        bitten := true
    return bitten
}
; Holds E to cast. True if the prompt is gone afterwards. Stops early on a bite.
HoldE() {
    Send "{e down}"
    end := A_TickCount + HOLD_E_MS
    while running && A_TickCount < end && !Bite()
        Sleep 40
    Send "{e up}"
    if bitten
        return false
    Sleep 300
    return running && !FindPrompt()
}
; The prompt's place on screen, or false if it doesn't show up in time (or on a bite).
WaitPrompt(ms) {
    end := A_TickCount + ms
    loop {
        if Bite()
            return false
        if p := FindPrompt()
            return p
        if !running || A_TickCount >= end
            return false
        Sleep 60
    }
}

; Looks for the prompt's key icon: a grey disc (48 px) holding a white key
; outline (27 px), on a near-black panel. Roblox draws it at a fixed size.
FindPrompt() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(Round(w * 0.12), Round(h * 0.075), Round(w * 0.76), Round(h * 0.78))
    found := false, y := 32
    while y < s.h - 60 && !found {
        x := 32
        while x < s.w - 60 {
            if IsDisc(NumGet(s.bits + (y * s.w + x) * 4, "uint")) && (q := IsKeyIcon(s, x, y)) {
                found := {x: q.x + Round(w * 0.12), y: q.y + Round(h * 0.075)}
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
    return r > 82 && r < 108 && Abs(r - g) < 5 && Abs(b - r) < 9
}
IsWhite(c) => ((c >> 16) & 0xFF) > 205 && ((c >> 8) & 0xFF) > 205 && (c & 0xFF) > 205
IsPanel(c) => Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) < 60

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
    frames := 0, inside := 0, won := 0, failed := 0, odd := 0, trace := ""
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
            if lastSeen && now - lastSeen > 500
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
        Hold(e + vel * LOOKAHEAD > 0)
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
    Send "{e up}{i up}{w up}{s up}"
}

IsTeal(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    return g > 90 && g < 185 && g >= b - 4 && g > r + 28 && b > r + 24
}

; How much a pixel counts as fish. The rod's gold handle swings across the bar, so
; gold counts for half: the handle scores low, but a gold fish is still seen.
Fishy(c) {
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF, mx := Max(r, g, b)
    if mx < 110 || mx - Min(r, g, b) < 60 || IsTeal(c)
        return 0
    return r >= g && g > b + 25 && g > r * 0.6 ? 0.5 : 1
}

; Finds the reel bar: {x, size} in window pixels (size = track height), or 0.
; The bar is a long vertical strip that is dark except for the teal zone and the fish.
FindBar() {
    WinGetClientPos , , &w, &h, WIN
    x0 := Round(w * BAR_BOX.x1), y0 := Round(h * BAR_BOX.y1)
    s := Snap(x0, y0, Round(w * (BAR_BOX.x2 - BAR_BOX.x1)), Round(h * (BAR_BOX.y2 - BAR_BOX.y1)))
    need := h * 0.09, best := 0, sumX := 0, cnt := 0, x := 0
    while x < s.w {
        first := -1, lastY := 0, teal := 0, y := 0
        while y < s.h {
            c := NumGet(s.bits + (y * s.w + x) * 4, "uint")
            isT := IsTeal(c)
            if isT || (Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF) <= 50 && (c & 0xFF) > 25) {
                if first < 0 || y - lastY > h * 0.022
                    first := y, teal := 0
                lastY := y, teal += isT
                if teal >= 4 && lastY - first >= need && lastY - first >= best * 0.9 {
                    if lastY - first > best * 1.1
                        sumX := 0, cnt := 0
                    best := Max(best, lastY - first), sumX += x, cnt++
                }
            }
            y += 4
        }
        x += 5
    }
    Free(s)
    return cnt ? {x: x0 + Round(sumX / cnt), size: best} : 0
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
    top := -1, bot := 0, sumX := 0, rows := 0, bTop := 0, bBot := 0, bX := 0, bRows := 0, y := 0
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
        cx := endX - (bestRun - 1) * sx / 2
        if bestRun >= 3 && Abs(cx - hw) < 12 * u {
            if top < 0 || y - bot > 22 * u
                top := y, sumX := 0, rows := 0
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
    lim := size * 1.1, hits := Map(), green := 0, red := 0, lo := bBot, hi := bTop
    for dir in [-1, 1] {
        y := dir < 0 ? bBot : bBot + sf
        while y >= 0 && y < s.h && Abs(y - out.zone) < lim {
            bright := 0, n := 0
            for x in cols {
                c := NumGet(s.bits + (y * s.w + x) * 4, "uint")
                r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
                mx := Max(r, g, b), mn := Min(r, g, b)
                if r > 180 && r >= g && g - b < 30 && mx - mn < 130
                    bright++
                else if q := Fishy(c)
                    n += q
                else if r > 50 && r < 90 && g < 45 && b < 50
                    red++
                else if g > 62 && g < 105 && r < 66 && b > 60 && b < 92 && g > r + 14
                    green++
            }
            if bright = 4
                break
            for x in left
                n += Fishy(NumGet(s.bits + (y * s.w + x) * 4, "uint"))
            if n
                hits[y] := n
            lo := Min(lo, y), hi := Max(hi, y)
            y += dir * sf
        }
    }
    Free(s)
    area := 4 * Max(1, (hi - lo) / sf)
    out.won := green > area * 0.35 ? 1 : 0
    out.failed := red > area * 0.35 ? 1 : 0

    ; fish = densest fish-sized group of coloured pixels
    best := 0
    for y0_, n0 in hits {
        n := 0, sum := 0
        loop 18 {
            yy := y0_ + (A_Index - 1) * sf
            if hits.Has(yy)
                n += hits[yy], sum += hits[yy] * yy
        }
        if n > best
            best := n, out.fish := sum / n
    }
    if best < 8
        out.fish := ""
    return out
}
SetState(s, ms) {
    global state, stateUntil
    state := s, stateUntil := A_TickCount + ms
}
Stats() => "landed " landed " / hooked " hooked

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

; Windows.Media.Ocr through COM.
OcrText(img, w, h) {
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
ReadGold() {
    WinGetClientPos , , &w, &h, WIN
    s := Snap(Round(w * GOLD_BOX.x1), Round(h * GOLD_BOX.y1), Round(w * (GOLD_BOX.x2 - GOLD_BOX.x1)), Round(h * (GOLD_BOX.y2 - GOLD_BOX.y1)))
    v := ""
    try {
        v := ReadNumber(s.bits, s.w, s.h, 2, 190, 20)
        if v = ""
            v := ReadNumber(s.bits, s.w, s.h, 3, 150, 20)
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
    if jump > 0 && jump <= 1000 && running
        earned += jump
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
    ui := {g: g, pages: [[], [], [], []], tabs: []}

    for i, name in ["Fishing", "Discord", "Log"]
        ui.tabs.Push(Button_(g, 16 + (i - 1) * 100, 14, 92, 30, name, ShowPage.Bind(i)))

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
    ui.start := Button_(g, 16, 336, 408, 40, "Start (F6)", (*) => Toggle(), "2E7D4F", p)
    g.SetFont("s9 c98A0AE")
    Put(p, "Text", "x16 y386 w408 h36", "F6 starts and pauses, F7 quits. Stand where the Fish prompt shows.`nIt only fishes while Roblox is the active window.")
    g.SetFont("s10 cE6E8EC")

    ; --- discord ---
    p := ui.pages[2]
    Put(p, "Text", "x16 y60 w408 h20", "Webhook link (keep this private)")
    ui.webhook := Put(p, "Edit", "x16 y82 w408 h26 Password Background1D212A -E0x200", cfg.webhook)
    Put(p, "Text", "x16 y120 w408 h20", "Your Discord user ID (who gets pinged)")
    ui.userId := Put(p, "Edit", "x16 y142 w408 h26 Background1D212A -E0x200", cfg.userId)
    Put(p, "Text", "x16 y183 w320 h20", "Ping me if nothing is caught for (minutes, 0 = off)")
    ui.alertMin := Put(p, "Edit", "x354 y180 w70 h26 Number Center Background1D212A -E0x200", cfg.alertMin)
    Put(p, "Text", "x16 y219 w320 h20", "Send a report every (minutes, 0 = off)")
    ui.reportMin := Put(p, "Edit", "x354 y216 w70 h26 Number Center Background1D212A -E0x200", cfg.reportMin)
    ui.startStop := Put(p, "Checkbox", "x16 y254 w408 h22" (cfg.startStop ? " Checked" : ""), "Also send a message when fishing starts or stops")
    Button_(g, 16, 290, 200, 34, "Save", SaveSettings, "2E7D4F", p)
    Button_(g, 224, 290, 200, 34, "Save and send test", TestWebhook, "2A2F3A", p)
    g.SetFont("s9 c98A0AE")
    ui.note := Put(p, "Text", "x16 y336 w408 h84", "")
    g.SetFont("s9 cC9CED8", "Consolas")

    ; --- log ---
    p := ui.pages[3]
    ui.log := Put(p, "Edit", "x16 y60 w408 h316 ReadOnly VScroll Background1D212A -E0x200", "")
    DllCall("uxtheme\SetWindowTheme", "ptr", ui.log.Hwnd, "wstr", "DarkMode_Explorer", "ptr", 0)
    SendMessage(0xC5, 0, 0, ui.log)                       ; no length limit
    g.SetFont("s10 cE6E8EC", "Segoe UI")
    Button_(g, 16, 386, 130, 34, "Copy report", CopyReport, "2A2F3A", p)
    Button_(g, 155, 386, 130, 34, "Test detection", TestDetection, "2A2F3A", p)
    Button_(g, 294, 386, 130, 34, "Open log folder", (*) => Run('explorer.exe "' A_ScriptDir '"'), "2A2F3A", p)

    ; --- issues (button in the bottom right corner, on every page) ---
    p := ui.pages[4]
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
    g.Add("Text", "x16 y434 w184 h30 +0x200", CREDIT "   |   Version " VERSION)
    g.SetFont("s10 cE6E8EC")
    ui.tabs.Push(Button_(g, 332, 434, 92, 30, "Issues", ShowPage.Bind(4)))
    ui.update := Button_(g, 204, 434, 120, 30, "", InstallUpdate, "2E7D4F")      ; only shown when there is a new version
    ui.update.Visible := false

    g.OnEvent("Close", (*) => (Log_("window closed"), ExitApp()))
    ShowPage(1)
    g.Show("w440 h476 NoActivate")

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
    Log_("test: gingerbread " (n = "" ? "not readable" : n))
    ui.g.Show()
}

HandleError(e, mode) {
    Log_("ERROR line " e.Line ": " CleanError(e) (e.Extra = "" ? "" : " [" SubStr(CleanError({Message: e.Extra}), 1, 80) "]"))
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
