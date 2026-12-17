-- fake game: runs the wheel script through scenarios and checks what it asks the game to do
local clock, game = 1000.0, { ticks = {}, hud = {}, paused = false, keys = {}, just = {}, controls = {}, sounds = {}, nextId = 1, anims = {}, logs = {} }
local ME = string.rep("\1", 16)
local npc = {}
for i = 1, 5 do npc[string.char(i + 1) .. string.rep("\9", 15)] = { x = i * 4, dead = i == 5, human = i ~= 4 } end
local mem = {}
local N = {}
N["PLAYER::PLAYER_PED_ID"] = function() return ME end
N["ENTITY::GET_ENTITY_COORDS"] = function(h) if h == ME then return 0, 0, 0 end return npc[h].x, 0, 0 end
N["STREAMING::HAS_ANIM_DICT_LOADED"] = function() game.dl = (game.dl or 0) + 1; return game.dl > 5 end
N["STREAMING::REQUEST_ANIM_DICT"] = function() end
N["TASK::PLAY_ENTITY_SCRIPTED_ANIM"] = function(h, b)
    game.anims[h] = { dict = buffer.readu32(b, 8), clip = buffer.readu32(b, 12), phase = buffer.readf32(b, 16), loop = buffer.readu32(b, 0x38) == 1, at = clock, blend = buffer.readf32(b, 0x20) }
    game.plays = (game.plays or 0) + 1
end
N["TASK::STOP_ANIM_TASK"] = function(h) game.anims[h] = nil end
N["ENTITY::IS_ENTITY_PLAYING_ANIM"] = function(h, d, c) local a = game.anims[h]; return a ~= nil and a.dict == d and a.clip == c end
N["ENTITY::GET_ENTITY_ANIM_CURRENT_TIME"] = function(h) local a = game.anims[h]; return a and (a.phase + ((game.still or clock) - a.at) / 10) % 1 or 0 end
N["ENTITY::DOES_ENTITY_EXIST"] = function(h) return npc[h] ~= nil end
N["ENTITY::IS_ENTITY_DEAD"] = function(h) return npc[h].dead end
N["PED::IS_PED_HUMAN"] = function(h) return npc[h].human end
N["PED::IS_PED_IN_ANY_VEHICLE"] = function() return false end
N["PED::GET_PED_NEARBY_PEDS"] = function(_, b) buffer.writeu32(b, 0, 0x1000); buffer.writeu32(b, 4, 0x7FF) end
N["PAD::IS_CONTROL_PRESSED"] = function(_, h) return game.controls[h] or false end
N["PAD::DISABLE_CONTROL_ACTION"] = function(_, h) game.offAt = game.offAt or {}; game.offAt[h] = clock end
for _, n in { "PAD::GET_CONTROL_NORMAL", "PAD::GET_CONTROL_UNBOUND_NORMAL" } do N[n] = function() return 0 end end
for _, n in { "CAMERA::GET_GAMEPLAY_CAM_ROT", "CAMERA::GET_FINAL_RENDERED_CAM_ROT" } do N[n] = function() return 0, 0, 0 end end
for _, n in { "MISC::SET_TIME_SCALE", "TASK::CLEAR_PED_TASKS", "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "PED::SET_PED_KEEP_TASK" } do N[n] = function() end end
N["MISC::_GET_PAUSE_STATE_FLAGS"] = function() return 0 end
local function joaat(s) local h = 0; for i = 1, #s do h = bit32.band(h + string.byte(string.lower(string.sub(s, i, i))), 0xFFFFFFFF); h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF); h = bit32.bxor(h, bit32.rshift(h, 6)) end
    h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF); h = bit32.bxor(h, bit32.rshift(h, 11)); return bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF) end
local LEN = {}
vise = {
    log = function(s) table.insert(game.logs, string.format("%8.2f %s", clock, s)) end, joaat = joaat, mm3_64 = function(s) return "0x" .. s end,
    native = { call = function(n, sig, ...) local f = N[n]; if not f then error("no native " .. n) end return f(...) end, handle_valid = function(h) return #h == 16 end },
    time = { clock = function() return clock end },
    memory = { read = function(a, size)
        local v = tonumber(string.sub(a, -8), 16); local b = buffer.create(size)
        if v == 0x1000 then local n = 0; for _ in npc do n += 1 end buffer.writeu32(b, 8, n); buffer.writeu32(b, 16, 16)
        else local i = (v - 0x1028) // 16; local k = 0; for h in npc do if k == i then buffer.writestring(b, 0, h) end k += 1 end end
        return b end },
    audio = { play_at = function(p) local id = game.nextId; game.nextId += 1; local len = game.len(p); game.sounds[id] = { path = p, at = clock, len = len }; table.insert(game.logs, string.format("%8.2f    SOUND %s (%.2f s)", clock, p, len)); return id end,
        stop = function(id) game.sounds[id] = nil; return true end, move = function() return true end, listener = function() end,
        playing = function(id) local s = game.sounds[id]; return s ~= nil and clock - s.at < s.len end },
    input = { is_down = function(k) return game.keys[k] or false end, just_pressed = function(k) local v = game.just[k]; return v or false end, is_key_down = function(v) local n = v >= 48 and v <= 90 and string.char(v) or v; return game.keys[v] or game.keys[n] or game.just[n] or false end,
        pad_connected = function() return false end, pad_is_down = function() return false end, pad_just_pressed = function() return false end, pad_type = function() return "" end, pad_backend = function() return "" end, pad_name = function() return "" end },
    ui = { on_hud = function(f) table.insert(game.hud, f) end, viewport_size = function() return 1920, 1080 end, draw_rect = function() end, draw_text = function() end, draw_image = function() return true end, push_clip_rect = function() end, pop_clip_rect = function() end, measure_text = function() return 10 end },
    on_tick = function(f) table.insert(game.ticks, f) end, on_unload = function() end, wait = function() end,
}
game.len = function(p)
    local id, kind, k = string.match(p, "emotewheel/([^/]+)/(%a+)_?r?(%d*)%.%a+$")
    local m = game.byId[id].music[kind]; assert(m, p); k = tonumber(k) or 0; assert(k <= m[3], p); return m[1] - k * m[2]
end
--SCRIPT--
game.byId = {}; for _, m in EMOTES do game.byId[m.id] = m end
local function step(sec) local e = clock + sec
    while clock < e do clock += 1 / 60
        if not game.paused then for _, f in game.ticks do f(1 / 60) end end
        game.just = {}; for _, f in game.hud do f() end end end
local function press(k) game.keys[k] = true; step(0.1); game.keys[k] = nil; step(0.05) end
local function pick(slot) game.keys.Z = true; step(0.1); W.page = slot // 8; game.just[tostring(slot % 8 + 1)] = true; step(0.1); game.keys.Z = nil; step(0.2) end
local function show(t) print("== " .. t); for _, l in game.logs do if not string.find(l, "wheel ") and not string.find(l, "highlight") and not string.find(l, "mouse:") then print(l) end end; game.logs = {} end
local function anim(h) local a = game.anims[h or ME]; return a and string.format("clip %08X loop %s phase0 %.3f", a.clip, tostring(a.loop), a.phase) or "none" end
local function inSync(what) -- dance time against music time
    if not E or not S then return end
    local mu = S.t0; local lenIntro = (E.m.music.intro and S.kind == "loop") and E.m.music.intro[1] * 1000 or 0
    local d = ((clock * 1000 - E.t0) - lenIntro - (clock * 1000 - mu)) % ((S.kind == "loop" and E.m.music.loop[1] or 1e9) * 1000); if d > 5e3 and S.kind == "loop" then d -= E.m.music.loop[1] * 1000 end
    print(string.format("   %s: dance minus music %.0f ms", what, d)) end
step(1)
local A = game.byId[TESTA]; local B = game.byId[TESTB]; local C = game.byId[TESTC]
pick(A.slot); step(3); print(A.name, anim(), "expected loop " .. string.format("%08X", joaat(A.clips.loop or A.clips.once))); inSync("playing"); show("play")
game.paused = true; step(5); print("sounds while paused:", next(game.sounds)); game.paused = false; step(0.5); inSync("after menu pause"); show("menu pause")
step(3); game.still = clock; step(3); print("sounds while clip still:", next(game.sounds)); for _, a in game.anims do a.at += clock - game.still end; game.still = nil; step(0.5); inSync("after frozen clip"); show("frozen clip")
step(40); inSync("after 40 s"); show("long run")
press(0xDE); step(2); local n = 0; for _ in game.anims do n += 1 end; print("dancing:", n, "(1 player + 3 humans alive expected)"); show("npc sync")
game.keys.W = true; step(0.5); game.keys.W = nil; step(1); print("player:", anim(), "music:", next(game.sounds) ~= nil); show("walk away")
press(0xDE); step(0.5); print("after # again:", next(game.anims), next(game.sounds)); show("npc off")
pick(B.slot); step(0.5); press(0xDE); step((B.ms.once or 5000) / 1000 + 1); print(B.name, next(game.anims), next(game.sounds)); show("one-shot")
pick(C.slot); step(2); game.keys.Z = true; step(1.5); game.keys.Z = nil; step(0.3); inSync("after wheel peek"); game.just.X = true; step(0.2); print(C.name, anim(), next(game.sounds)); show("stop key")

-- ] = only the NPCs
local function count() local n = 0; for h in game.anims do if h ~= ME then n += 1 end end; return n end
step(1); press(0xDD); step(2); print("] after a stopped emote: player", anim(), "NPCs", count(), "music", next(game.sounds) ~= nil, "(none, 3, true)")
game.keys.W = true; step(1); game.keys.W = nil; step(0.5); print("walking does not stop them: NPCs", count(), "(3)")
press(0xDD); step(0.5); print("] again: NPCs", count(), "music", next(game.sounds) ~= nil, "(0, false)"); show("npc only off")
pick(A.slot); step(3); press(0xDD); step(1); print("] while dancing: player", anim(), "NPCs", count(), "(none, 3)"); press(0xDE); step(0.5); print("# stops them: NPCs", count(), "(0)"); show("npc only while dancing")
game.keys.Z = true; step(0.1); W.page = C.slot // 8; game.just[tostring(C.slot % 8 + 1)] = true; step(0.1); press(0xDD); game.keys.Z = nil; step(2)
print("] on the open wheel: player", anim(), "NPCs", count(), "playing", E and E.m.name, "(none, 3, " .. C.name .. ")"); press(0xDD); step(0.5); print("off: NPCs", count(), "(0)"); show("npc only from the wheel")

-- L1 on the open wheel turns the page and must not reach the game's holster button, also not when it is let go last
local HOL, LB, DL = joaat("INPUT_TOGGLE_HOLSTER"), 0xCBD5B26E, 0xAD7FCC5B
local function off() return game.offAt[HOL] ~= nil and clock - game.offAt[HOL] < 0.1 end
step(1); local r = { off() }; game.controls[DL] = true; step(0.2); local pg = W.page; r[2] = off(); game.controls[LB] = true; step(0.2); r[3] = off(); r[4] = W.page ~= pg
game.controls[DL] = nil; step(0.6); r[5] = off(); game.controls[LB] = nil; step(0.2); r[6] = off(); step(0.5); r[7] = off()
print("holster off: closed/open/L1/page turned/closed with L1 held/let go/later", table.unpack(r)); print("expected                                                               ", false, true, true, pages > 1, true, true, false)
