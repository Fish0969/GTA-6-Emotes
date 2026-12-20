return [==[
; =====================================================================================
;  Emote Wheel - settings and key binds       (save this file, then restart the game)
;  Only change what is behind the = signs. The first and the last line of the file have to stay as they are.
; =====================================================================================
;
;  CONTROLLER BUTTON NAMES (PlayStation or Xbox name - both work, the wheel shows the one you write):
;     DPAD_UP  DPAD_DOWN  DPAD_LEFT  DPAD_RIGHT
;     L1 = LB      left shoulder button         R1 = RB      right shoulder button
;     L2 = LT      left trigger                 R2 = RT      right trigger
;     L3 = LS      press the left stick in      R3 = RS      press the right stick in
;     CROSS = A    CIRCLE = B    SQUARE = X    TRIANGLE = Y  TOUCHPAD = SHARE = BACK = SELECT
;     NONE         turns that bind off
;
;  KEYBOARD KEY NAMES:
;     letters A-Z, digits 0-9, F1-F24, NUMPAD0-NUMPAD9,
;     TAB CAPSLOCK SHIFT LSHIFT RSHIFT CTRL LCTRL RCTRL ALT LALT RALT SPACE ENTER BACKSPACE
;     INSERT DELETE HOME END PAGEUP PAGEDOWN UP DOWN LEFT RIGHT,
;     MOUSE3 (wheel click) MOUSE4 MOUSE5 (side buttons),  ` - = [ ] ; ' # , . / \   (as on a UK keyboard)
;     NONE         turns that bind off
;
;  EXAMPLES:
;     Open=DPAD_UP                hold D-pad Up to open the wheel
;     Open=LB                     hold the left bumper instead (same as Open=L1)
;     PagePrev=LT                 change page with the triggers instead of the bumpers
;     Open=MOUSE4                 keyboard: hold the mouse side button
;     Open=DPAD_DOWN+A            COMBO: hold D-pad Down, then press A - the wheel stays open while you hold A
;     Open=DPAD_RIGHT>DPAD_UP     SEQUENCE: tap D-pad Right, then hold D-pad Up within ComboTime
;     NpcSync=L3+R3               hold L3 and click R3 for NPC sync
;     Open=CTRL+Z                 keyboard combo
;
;  GOOD TO KNOW:
;   - The press that opens the wheel still reaches the game (D-pad Up also takes the phone out), so pick a button whose
;     quick press does little on foot.
;   - If a bind doesn't react, look for the line "emotewheel: binds" in vise.log in your launcher's folder: it shows what was read.

[General]
; Music=ON plays each emote's music, Music=OFF dances without music
Music=ON
; Volume = emote music volume, 1-100
Volume=100
; Speed = dance speed in percent (100 = normal, 70 = slower, 10-300). The music stays at its normal speed.
Speed=100
; ComboTime = how long (ms) a sequence bind (A>B) waits for the second button
ComboTime=2000
; NPC sync: people within NpcRadius metres join in, at most NpcMax of them
NpcRadius=30
NpcMax=20
; NpcStoryPeds=ON lets mission and story characters join in, OFF leaves them alone
NpcStoryPeds=ON

[Controller]
Open=DPAD_LEFT
; a second button that opens the wheel as well
Open2=NONE
PagePrev=LB
PageNext=RB
; a second pair of page buttons
PagePrev2=NONE
PageNext2=NONE
; nearby people dance with you / only they dance / stop the dance (walking away always stops it)
NpcSync=RS
NpcOnly=NONE
Stop=NONE

[Keyboard]
Open=Z
Open2=NONE
PagePrev=Q
PageNext=E
PagePrev2=NONE
PageNext2=NONE
NpcSync=#
NpcOnly=]
Stop=X

[EmoteSpeed]
; a speed for one emote only, with the name it has on the wheel. Example (without the ; in front):
; Floss=80
]==]
