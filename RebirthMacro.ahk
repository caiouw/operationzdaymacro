#Requires AutoHotkey v2.0
#SingleInstance Force

; ============================================================
;  Rebirth Macro
;    F6  = start / stop
;    F7  = setup (take the screenshots again)
;    F8  = show what the macro sees
;    F10 = quit
; ============================================================

; ---- Settings you can change ----
ClickDelay  := 30      ; milliseconds between idle clicks (lower = faster)
CheckEvery  := 250     ; milliseconds between checks of the strength bar
MatchNeeded := 0.70    ; how closely a button must match its picture (0 to 1)

; ------------------------------------------------------------
SendMode "Event"
SetMouseDelay -1
SetDefaultMouseSpeed 0
CoordMode "Mouse", "Screen"
CoordMode "ToolTip", "Screen"
OnExit CleanUp

DataDir    := A_ScriptDir "\data"
ExampleDir := A_ScriptDir "\examples"
IniFile    := DataDir "\setup.ini"

Running   := false
LoopAlive := false
InSetup   := false
WaitingForKey := false
SetupKey  := ""
Pressing  := false     ; true while the macro holds the mouse button
Rebirths  := 0
FailsInRow := 0
StartedAt := 0
BoxesOn   := false
Frames    := Map()
Items     := Map()     ; the pictures and positions saved during setup
IdleSpot  := {x: 0, y: 0}
GameWin   := {x: 0, y: 0, w: 0, h: 0}

Steps := [
    {id: "bar", name: "the strength bar", text: "Get your strength to MAX.`nThen drag a box around the whole orange bar that says MAX!"},
    {id: "ready", name: "REBIRTH READY!", text: "Stay at MAX.`nDrag a box around the gold REBIRTH READY! button."},
    {id: "confirm", name: "REBIRTH! in the menu", text: "Click REBIRTH READY! yourself so the menu opens. Do not rebirth yet.`nMove your mouse off the buttons, then drag a box around the big gold REBIRTH! button."},
    {id: "close", name: "CLOSE in the menu", text: "Keep the menu open.`nDrag a box around the red CLOSE button."}
]

; Parts of the screen that hold buttons (1920x1080). Idle clicks are not allowed here.
NoClickZones := [
    [0, 0, 1920, 24], [0, 24, 180, 150], [670, 24, 1250, 215], [0, 355, 150, 760],
    [0, 810, 500, 1010], [615, 680, 1305, 1010], [1310, 750, 1670, 1010],
    [1650, 285, 1920, 670], [460, 255, 1460, 800], [0, 1010, 1920, 1080]
]

; ---- Status box ----
Overlay := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000020")
Overlay.BackColor := "202020"
Overlay.MarginX := 10, Overlay.MarginY := 6
Overlay.SetFont("s12 bold cWhite", "Segoe UI")
OverlayState := Overlay.AddText("w300", "")
Overlay.SetFont("s9 norm cCCCCCC", "Segoe UI")
OverlayInfo := Overlay.AddText("w300 r2 y+2", "")
WinSetTransparent 220, Overlay
Overlay.Show("x10 y160 NoActivate")

if LoadSetup()
    ShowIdle()
else
    ShowStatus("SETUP NEEDED", "FFCC44", "Open the game, then press F7")

; ============================ Keys ===========================

*F6:: ToggleRun()
*F7:: {
    global Running := false
    SetTimer StartSetup, -50
}
*F8:: ToggleBoxes()
*F10:: ExitApp()

#HotIf WaitingForKey && GameWindow()
*r:: SetSetupKey("go")
*Esc:: SetSetupKey("cancel")
#HotIf

SetSetupKey(value) {
    global SetupKey := value
}

ToggleRun() {
    global Running, StartedAt, Rebirths, FailsInRow
    KeyWait "F6"
    if InSetup
        return
    if Running {
        Running := false
        return
    }
    if !Items.Count {
        ShowStatus("SETUP NEEDED", "FFCC44", "Open the game, then press F7")
        return
    }
    if BoxesOn
        ToggleBoxes()
    Rebirths := 0, FailsInRow := 0, StartedAt := A_TickCount
    Running := true
    SetTimer RunLoop, -1
}

; ========================= Main loop =========================

RunLoop() {
    global Running, LoopAlive, Rebirths, FailsInRow
    LoopAlive := true
    nextCheck := 0, nextMenuCheck := 0, readyHits := 0, fullSince := 0
    while Running {
        if (problem := GameProblem()) {
            ShowStatus("PAUSED", "FFCC44", problem)
            readyHits := 0, fullSince := 0
            Wait(200)
            continue
        }
        if (A_TickCount >= nextCheck) {
            nextCheck := A_TickCount + CheckEvery
            ShowStatus("CLICKING", "55DD77", "Rebirths: " Rebirths "   Time: " RunTime() "`nF6 to stop")
            if BarIsFull() {
                if !fullSince
                    fullSince := A_TickCount
                readyHits := Sees("ready") ? readyHits + 1 : 0
            } else {
                readyHits := 0, fullSince := 0
                ; a menu left open would block the game, so close it
                if (A_TickCount >= nextMenuCheck) {
                    nextMenuCheck := A_TickCount + 1000
                    if Sees("close") {
                        ClickUntil("close", () => !Sees("close"), 3)
                        continue
                    }
                }
            }
            ; MAX = bar full and REBIRTH READY! showing, or bar full for 6 seconds straight
            if (readyHits >= 3 || (fullSince && A_TickCount - fullSince > 6000)) {
                if DoRebirth() {
                    Rebirths += 1
                    FailsInRow := 0
                } else if Running {
                    FailsInRow += 1
                    if (FailsInRow >= 5) {
                        Running := false
                        LoopAlive := false
                        ShowStatus("STOPPED", "FF5555", "Rebirth failed 5 times in a row.`nPress F7 to redo setup.")
                        return
                    }
                    Wait(2000)
                }
                readyHits := 0, fullSince := 0
                continue
            }
        }
        IdleClick()
    }
    LoopAlive := false
    ShowIdle()
}

DoRebirth() {
    ShowStatus("REBIRTHING", "66BBFF", "Opening the rebirth menu")
    if !ClickUntil("ready", () => Sees("confirm"), 3) {
        if Sees("close")
            ClickUntil("close", () => !Sees("close"), 3)
        return false
    }
    Wait(350)                                  ; let the menu finish opening
    ShowStatus("REBIRTHING", "66BBFF", "Pressing REBIRTH!")
    ClickUntil("confirm", () => !Sees("confirm"), 3)
    Wait(600)
    if Sees("close") {
        ShowStatus("REBIRTHING", "66BBFF", "Closing the menu")
        ClickUntil("close", () => !Sees("close"), 3)
    }
    Wait(1200)                                 ; let the strength bar come back
    return Running && !Sees("close") && !(BarIsFull() && Sees("ready"))
}

ClickUntil(id, test, tries) {
    loop tries {
        if !Running || GameProblem()
            return false
        ClickButton(id)
        if WaitFor(test, 2500)
            return true
    }
    return false
}

WaitFor(test, ms) {
    endAt := A_TickCount + ms
    while Running && A_TickCount < endAt {
        if test()
            return true
        Wait(80)
    }
    return false
}

Wait(ms) {                                     ; like Sleep, but F6 cuts it short
    endAt := A_TickCount + ms
    while Running && A_TickCount < endAt
        Sleep 20
}

; =========================== Mouse ===========================

ClickButton(id) {
    x := Items[id].x + Items[id].w // 2
    y := Items[id].y + Items[id].h // 2
    MouseMove x - 4, y - 3, 0                  ; a small nudge so Roblox notices the mouse
    Sleep 40
    MouseMove x, y, 0
    Sleep 60
    Press(40)
}

IdleClick() {
    MouseMove IdleSpot.x, IdleSpot.y, 0
    Press(10)
    Sleep ClickDelay
}

Press(holdTime) {
    global Pressing
    if !Running || GameProblem()               ; never click outside the game
        return
    Pressing := true
    Click "Down"
    Sleep holdTime
    Click "Up"
    Pressing := false
}

; ======================== Game window ========================

GameWindow() {                                 ; the Roblox window, if it is in front
    try {
        hwnd := WinExist("A")
        if hwnd && (WinGetProcessName(hwnd) = "RobloxPlayerBeta.exe" || WinGetTitle(hwnd) == "Roblox")
            return hwnd
    }
    return 0
}

GameProblem() {                                ; "" when it is safe to click
    if !(hwnd := GameWindow())
        return "Click on the Roblox window to continue"
    try WinGetClientPos &x, &y, &w, &h, hwnd
    catch
        return "Click on the Roblox window to continue"
    if (x != GameWin.x || y != GameWin.y || w != GameWin.w || h != GameWin.h)
        return "The Roblox window moved or changed size.`nPut it back, or press F7 to redo setup."
    return ""
}

; ========================= Detection =========================

Sees(id) => Score(id) >= MatchNeeded

; Compares the screen with a saved picture. 1 = same, 0 = unrelated, below 0 = opposite.
; Only the pattern matters, so a pulsing or dimmed button still matches.
Score(id) {
    it := Items[id]
    cols := it.cols + 4, rows := it.rows + 4   ; 2 extra cells on each side, in case it shifts
    live := ToGray(GrabScreen(it.x - 8, it.y - 8, cols * 4, rows * 4, cols, rows), cols * rows)
    best := -1.0
    for dy in [2, 1, 3, 0, 4] {
        for dx in [2, 1, 3, 0, 4] {
            s := Correlate(live, cols, dx, dy, it)
            if (s > best)
                best := s
            if (best > 0.92)
                return best
        }
    }
    return best
}

Correlate(live, stride, dx, dy, it) {
    sum := 0, sq := 0, cross := 0.0, k := 0
    tpl := it.tpl
    loop it.rows {
        p := (dy + A_Index - 1) * stride + dx
        loop it.cols {
            v := live[++p]
            sum += v
            sq += v * v
            cross += v * tpl[++k]
        }
    }
    spread := sq - sum * sum / k
    if (spread / k < 30)                       ; a plain, flat area is never a button
        return 0.0
    return cross / Sqrt(spread)
}

; True when the right end of the bar has the same orange as in the saved picture
BarIsFull() {
    it := Items["bar"]
    if (it.stripW < 1)
        return false
    px := GrabScreen(it.x + it.stripX, it.y, it.stripW, it.h, it.stripW, it.h)
    return ColorShare(px, it.stripW * it.h, it) >= it.stripShare * 0.7
}

ColorShare(px, count, it) {
    hits := 0
    loop count
        hits += IsColor(NumGet(px, (A_Index - 1) * 4, "UInt"), it)
    return hits / count
}

IsColor(c, it) => Abs((c >> 16 & 255) - it.r) < 45 && Abs((c >> 8 & 255) - it.g) < 45 && Abs((c & 255) - it.b) < 45

ToGray(px, count) {
    gray := []
    gray.Capacity := count
    loop count {
        c := NumGet(px, (A_Index - 1) * 4, "UInt")
        gray.Push(((c >> 16 & 255) * 77 + (c >> 8 & 255) * 150 + (c & 255) * 29) >> 8)
    }
    return gray
}

; ===================== Saved pictures ========================

LoadSetup() {
    global Items, IdleSpot, GameWin
    try {
        loaded := Map()
        for step in Steps {
            id := step.id
            it := {}
            for key in ["x", "y", "w", "h"]
                it.%key% := Integer(IniRead(IniFile, id, key))
            if (id = "bar")
                ReadBar(it, DataDir "\" id ".png")
            else
                ReadButton(it, DataDir "\" id ".png")
            loaded[id] := it
        }
        spot := {x: Integer(IniRead(IniFile, "idle", "x")), y: Integer(IniRead(IniFile, "idle", "y"))}
        win := {}
        for key in ["x", "y", "w", "h"]
            win.%key% := Integer(IniRead(IniFile, "window", key))
    } catch {
        return false
    }
    Items := loaded, IdleSpot := spot, GameWin := win
    return true
}

ReadButton(it, file) {
    it.cols := it.w // 4, it.rows := it.h // 4
    count := it.cols * it.rows
    gray := ToGray(GrabFile(file, it.w, it.h, it.cols, it.rows), count)
    sum := 0
    for v in gray
        sum += v
    mean := sum / count, sq := 0.0
    for v in gray
        sq += (v - mean) ** 2
    if (sq < 1)
        throw Error("This picture is one flat color")
    size := Sqrt(sq)
    it.tpl := []
    for v in gray
        it.tpl.Push((v - mean) / size)
}

ReadBar(it, file) {
    px := GrabFile(file, it.w, it.h, it.w, it.h)
    count := it.w * it.h
    ; find the most common bright color: that is the bar's fill
    tally := Map(), bestKey := -1, bestCount := 0
    loop count {
        c := NumGet(px, (A_Index - 1) * 4, "UInt")
        r := c >> 16 & 255, g := c >> 8 & 255, b := c & 255
        if (Max(r, g, b) < 110 || Max(r, g, b) - Min(r, g, b) < 60)
            continue
        key := (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4)
        n := tally.Get(key, 0) + 1
        tally[key] := n
        if (n > bestCount)
            bestCount := n, bestKey := key
    }
    if (bestKey < 0)
        throw Error("No bar color found")
    it.r := (bestKey >> 8) * 16 + 8, it.g := (bestKey >> 4 & 15) * 16 + 8, it.b := (bestKey & 15) * 16 + 8
    ; find where the fill starts and ends from left to right
    left := -1, right := -1
    loop it.w {
        x := A_Index - 1, hits := 0
        loop it.h
            hits += IsColor(NumGet(px, ((A_Index - 1) * it.w + x) * 4, "UInt"), it)
        if (hits / it.h >= 0.35) {
            if (left < 0)
                left := x
            right := x
        }
    }
    if (left < 0)
        throw Error("No bar color found")
    fill := right - left + 1
    it.coverage := fill / it.w
    it.stripW := Max(6, Round(fill * 0.04))
    it.stripX := Max(0, right - Max(3, Round(fill * 0.01)) - it.stripW + 1)
    hits := 0
    loop it.h {
        row := A_Index - 1
        loop it.stripW
            hits += IsColor(NumGet(px, (row * it.w + it.stripX + A_Index - 1) * 4, "UInt"), it)
    }
    it.stripShare := hits / (it.stripW * it.h)
}

; ===================== Screen and files ======================

GetScreenDC() => DllCall("GetDC", "Ptr", 0, "Ptr")
FreeScreenDC(dc) => DllCall("ReleaseDC", "Ptr", 0, "Ptr", dc)

GrabScreen(x, y, w, h, dw, dh) {
    dc := GetScreenDC()
    px := CopyPixels(dc, x, y, w, h, dw, dh)
    FreeScreenDC(dc)
    return px
}

GrabFile(file, w, h, dw, dh) {
    if !FileExist(file)
        throw Error("Missing " file)
    bmp := LoadPicture(file, "GDI+")
    if !bmp
        throw Error("Could not read " file)
    dc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
    old := DllCall("SelectObject", "Ptr", dc, "Ptr", bmp, "Ptr")
    px := CopyPixels(dc, 0, 0, w, h, dw, dh)
    DllCall("SelectObject", "Ptr", dc, "Ptr", old)
    DllCall("DeleteDC", "Ptr", dc)
    DllCall("DeleteObject", "Ptr", bmp)
    return px
}

CopyPixels(src, x, y, w, h, dw, dh) {          ; copies an area, shrunk to dw x dh pixels
    mem := DllCall("CreateCompatibleDC", "Ptr", src, "Ptr")
    info := Buffer(40, 0)
    NumPut("UInt", 40, "Int", dw, "Int", -dh, "UShort", 1, "UShort", 32, info)
    bits := 0
    bmp := DllCall("CreateDIBSection", "Ptr", mem, "Ptr", info, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
    old := DllCall("SelectObject", "Ptr", mem, "Ptr", bmp, "Ptr")
    DllCall("SetStretchBltMode", "Ptr", mem, "Int", 4)
    DllCall("SetBrushOrgEx", "Ptr", mem, "Int", 0, "Int", 0, "Ptr", 0)
    DllCall("StretchBlt", "Ptr", mem, "Int", 0, "Int", 0, "Int", dw, "Int", dh
        , "Ptr", src, "Int", x, "Int", y, "Int", w, "Int", h, "UInt", 0x00CC0020)
    DllCall("GdiFlush")
    px := Buffer(dw * dh * 4)
    DllCall("RtlMoveMemory", "Ptr", px, "Ptr", bits, "UPtr", dw * dh * 4)
    DllCall("SelectObject", "Ptr", mem, "Ptr", old)
    DllCall("DeleteObject", "Ptr", bmp)
    DllCall("DeleteDC", "Ptr", mem)
    return px
}

CopyBitmap(src, x, y, w, h) {                  ; copies an area into a new bitmap
    mem := DllCall("CreateCompatibleDC", "Ptr", src, "Ptr")
    bmp := DllCall("CreateCompatibleBitmap", "Ptr", src, "Int", w, "Int", h, "Ptr")
    old := DllCall("SelectObject", "Ptr", mem, "Ptr", bmp, "Ptr")
    DllCall("BitBlt", "Ptr", mem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", src, "Int", x, "Int", y, "UInt", 0x00CC0020)
    DllCall("SelectObject", "Ptr", mem, "Ptr", old)
    DllCall("DeleteDC", "Ptr", mem)
    return bmp
}

SavePng(bmp, file) {
    lib := DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    input := Buffer(24, 0)
    NumPut("UInt", 1, input)
    token := 0, image := 0
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", input, "Ptr", 0)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", bmp, "Ptr", 0, "Ptr*", &image)
    png := Buffer(16)
    DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", png)
    result := DllCall("gdiplus\GdipSaveImageToFile", "Ptr", image, "WStr", file, "Ptr", png, "Ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", image)
    DllCall("gdiplus\GdiplusShutdown", "Ptr", token)
    DllCall("FreeLibrary", "Ptr", lib)
    if result
        throw Error("Could not save " file)
}

; =========================== Setup ===========================

StartSetup() {
    global InSetup
    if InSetup
        return
    if LoopAlive {                             ; let the macro finish stopping first
        SetTimer StartSetup, -100
        return
    }
    InSetup := true
    if BoxesOn
        ToggleBoxes()
    Overlay.Hide()
    done := false
    try done := RunSetup()
    catch as err
        MsgBox "Setup hit a problem:`n" err.Message, "Rebirth Macro", "Icon! 0x40000"
    ToolTip
    InSetup := false
    Overlay.Show("x10 y160 NoActivate")
    if done && LoadSetup()
        ShowStatus("READY", "FFFFFF", "Setup saved.`nF6 to start   F8 to check what it sees")
    else if Items.Count
        ShowIdle()
    else
        ShowStatus("SETUP NEEDED", "FFCC44", "Open the game, then press F7")
}

RunSetup() {
    DirCreate DataDir
    total := Steps.Length + 1
    taken := Map()
    game := 0
    for n, step in Steps {
        loop {
            if !AskForKey("Step " n " of " total, step.text, step.id, "Press R when you are ready")
                return false
            game := GameWindow()
            Sleep 150
            if !(area := SelectArea("Drag a box around " step.name "`nRight-click to go back"))
                continue
            file := DataDir "\new_" step.id ".png"
            SavePng(area.bmp, file)
            DllCall("DeleteObject", "Ptr", area.bmp)
            it := {x: area.x, y: area.y, w: area.w, h: area.h}
            note := ""
            try {
                if (step.id = "bar") {
                    ReadBar(it, file)
                    if (it.coverage < 0.85)
                        note := "Careful: the bar does not look full. Retake this at MAX, with the box close to the bar."
                } else {
                    ReadButton(it, file)
                }
            } catch {
                note := "Careful: I could not find the " (step.id = "bar" ? "orange bar" : "button") " in this picture. Please retake it."
            }
            if ConfirmPicture(step.name, file, note) {
                taken[step.id] := it
                break
            }
        }
        try WinActivate game
    }
    ; last step: the place to click while waiting
    extra := ""
    loop {
        if !AskForKey("Step " total " of " total, "Close the menu with CLOSE. You do not have to rebirth.`nPoint your mouse at an empty part of the wall. The green box is a good spot." extra
            , "idle", "Press R to save the spot", true)
            return false
        MouseGetPos &mx, &my
        if !(bad := SpotProblem(mx, my, taken))
            break
        extra := "`n`n" bad
    }
    game := GameWindow()
    WinGetClientPos &wx, &wy, &ww, &wh, game
    for id, it in taken {
        FileMove DataDir "\new_" id ".png", DataDir "\" id ".png", true
        for key in ["x", "y", "w", "h"]
            IniWrite it.%key%, IniFile, id, key
    }
    IniWrite mx, IniFile, "idle", "x"
    IniWrite my, IniFile, "idle", "y"
    IniWrite wx, IniFile, "window", "x"
    IniWrite wy, IniFile, "window", "y"
    IniWrite ww, IniFile, "window", "w"
    IniWrite wh, IniFile, "window", "h"
    return true
}

SpotProblem(x, y, taken) {
    for id, it in taken {
        if (x >= it.x - 10 && x <= it.x + it.w + 10 && y >= it.y - 10 && y <= it.y + it.h + 10)
            return "That spot is on a button. Pick an empty spot."
    }
    if (A_ScreenWidth = 1920 && A_ScreenHeight = 1080) {
        for z in NoClickZones {
            if (x >= z[1] && x <= z[3] && y >= z[2] && y <= z[4])
                return "That spot is where buttons or menus appear. Pick another spot."
        }
    }
    return ""
}

; Shows the instructions and waits for R. Returns false if cancelled.
AskForKey(title, text, example, keyText, showSpot := false) {
    global WaitingForKey, SetupKey
    g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +Border +E0x08000000")
    g.BackColor := "202020"
    g.MarginX := 14, g.MarginY := 10
    g.SetFont("s12 bold cFFCC44", "Segoe UI")
    g.AddText("w410", title)
    g.SetFont("s10 norm cWhite")
    g.AddText("w410", text)
    if FileExist(ExampleDir "\" example ".png")
        g.AddPicture("w410 h-1", ExampleDir "\" example ".png")
    g.SetFont("s10 bold c55DD77")
    g.AddText("w410", keyText)
    g.SetFont("s9 norm cCCCCCC")
    g.AddText("w410", "Click on the game first if R does nothing. Esc cancels setup.")
    g.SetFont("s9 norm c000000")
    g.AddButton("w110", "Cancel setup").OnEvent("Click", (*) => SetSetupKey("cancel"))
    g.Show("x10 y150 NoActivate")
    if showSpot && A_ScreenWidth = 1920 && A_ScreenHeight = 1080
        DrawFrame("spot", 585, 155, 30, 30, "55DD77")
    SetupKey := ""
    WaitingForKey := true
    while (SetupKey = "")
        Sleep 30
    WaitingForKey := false
    RemoveFrame("spot")
    g.Destroy()
    return SetupKey = "go"
}

; Freezes the screen and lets you drag a box. Returns 0 if you right-click.
SelectArea(hint) {
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    dc := GetScreenDC()
    shot := CopyBitmap(dc, vx, vy, vw, vh)
    FreeScreenDC(dc)
    g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
    g.MarginX := 0, g.MarginY := 0
    g.AddPicture("x0 y0 w" vw " h" vh, "HBITMAP:*" shot)
    g.Show("x" vx " y" vy " w" vw " h" vh)
    OnMessage 0x20, CrossCursor
    result := 0
    note := ""
    loop {
        while !GetKeyState("LButton", "P") && !GetKeyState("RButton", "P") {
            MouseGetPos &x, &y
            ToolTip note hint, x + 20, y + 20
            Sleep 15
        }
        if GetKeyState("RButton", "P") {
            KeyWait "RButton"
            break
        }
        MouseGetPos &x1, &y1
        while GetKeyState("LButton", "P") {
            MouseGetPos &x2, &y2
            DrawFrame("select", Min(x1, x2), Min(y1, y2), Abs(x2 - x1), Abs(y2 - y1), "FF3030")
            Sleep 15
        }
        MouseGetPos &x2, &y2
        RemoveFrame("select")
        w := Abs(x2 - x1) // 4 * 4, h := Abs(y2 - y1) // 4 * 4
        if (w < 24 || h < 12) {
            note := "That box was too small. Hold the left button and drag.`n"
            continue
        }
        x := Min(x1, x2), y := Min(y1, y2)
        mem := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        old := DllCall("SelectObject", "Ptr", mem, "Ptr", shot, "Ptr")
        result := {x: x, y: y, w: w, h: h, bmp: CopyBitmap(mem, x - vx, y - vy, w, h)}
        DllCall("SelectObject", "Ptr", mem, "Ptr", old)
        DllCall("DeleteDC", "Ptr", mem)
        break
    }
    ToolTip
    OnMessage 0x20, CrossCursor, 0
    g.Destroy()
    DllCall("DeleteObject", "Ptr", shot)
    return result
}

CrossCursor(*) {
    static cross := DllCall("LoadCursor", "Ptr", 0, "Ptr", 32515, "Ptr")
    DllCall("SetCursor", "Ptr", cross)
    return true
}

ConfirmPicture(name, file, note) {
    answer := ""
    g := Gui("+AlwaysOnTop -MinimizeBox -DPIScale", "Is this right?")
    g.SetFont("s10", "Segoe UI")
    g.AddText("w420", "This is what I saved for " name ":")
    g.AddPicture("w420 h-1", file)
    if (note != "") {
        g.SetFont("s10 bold cCC0000")
        g.AddText("w420", note)
        g.SetFont("s10 norm c000000")
    }
    g.AddButton("w200", "Retake").OnEvent("Click", Choose.Bind("retake"))
    g.AddButton("x+20 w200 " (note = "" ? "Default" : ""), "Looks good").OnEvent("Click", Choose.Bind("good"))
    g.OnEvent("Close", Choose.Bind("retake"))
    g.Show()
    while (answer = "")
        Sleep 30
    g.Destroy()
    return answer = "good"

    Choose(value, *) {
        answer := value
    }
}

; ====================== What it sees (F8) ====================

ToggleBoxes() {
    global BoxesOn
    KeyWait "F8"
    if InSetup || (Running && !BoxesOn)
        return
    if !Items.Count {
        ShowStatus("SETUP NEEDED", "FFCC44", "Open the game, then press F7")
        return
    }
    BoxesOn := !BoxesOn
    if BoxesOn {
        for id, color in Map("bar", "FF9900", "ready", "FFDD00", "confirm", "55DD77", "close", "FF5555")
            DrawFrame(id, Items[id].x, Items[id].y, Items[id].w, Items[id].h, color)
        DrawFrame("idle", IdleSpot.x - 10, IdleSpot.y - 10, 20, 20, "66BBFF")
        SetTimer ShowScores, 400
        ShowScores()
    } else {
        SetTimer ShowScores, 0
        for id in ["bar", "ready", "confirm", "close", "idle"]
            RemoveFrame(id)
        if !Running
            ShowIdle()
    }
}

ShowScores() {
    if !BoxesOn
        return
    Mark(id) => Max(0, Round(Score(id) * 100)) "%" (Sees(id) ? " YES" : " no")
    ShowStatus("CHECKING", "66BBFF", "Bar full: " (BarIsFull() ? "YES" : "no") "   Ready: " Mark("ready")
        . "`nRebirth!: " Mark("confirm") "   Close: " Mark("close"))
}

; =========================== Display =========================

ShowStatus(state, color, info) {
    static last := ""
    if (last == state color info)
        return
    last := state color info
    OverlayState.SetFont("c" color)
    OverlayState.Value := state
    OverlayInfo.Value := info
}

ShowIdle() {
    ShowStatus("STOPPED", "FFFFFF", (StartedAt ? "Rebirths last run: " Rebirths "`n" : "") "F6 start   F7 setup   F8 check   F10 quit")
}

RunTime() {
    s := (A_TickCount - StartedAt) // 1000
    return Format("{:02}:{:02}:{:02}", s // 3600, Mod(s // 60, 60), Mod(s, 60))
}

DrawFrame(name, x, y, w, h, color) {           ; a colored outline just outside the area
    d := 3
    if !Frames.Has(name) {
        Frames[name] := []
        loop 4 {
            g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000020")
            g.BackColor := color
            Frames[name].Push(g)
        }
    }
    sides := [[x - d, y - d, w + 2 * d, d], [x - d, y + h, w + 2 * d, d], [x - d, y, d, h], [x + w, y, d, h]]
    for i, s in sides
        Frames[name][i].Show("NoActivate x" s[1] " y" s[2] " w" Max(1, s[3]) " h" Max(1, s[4]))
}

RemoveFrame(name) {
    if !Frames.Has(name)
        return
    for g in Frames[name]
        g.Destroy()
    Frames.Delete(name)
}

CleanUp(*) {
    if Pressing
        Click "Up"
}
