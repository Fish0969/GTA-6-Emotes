-- GTA VI Fortnite emote wheel (VISE Luau script). Generated file, edit the template instead.
-- Controller: hold D-pad LEFT = wheel, right stick = pick, LB/RB = page, release = start, moving = stop (read through the game's controls).
-- Keyboard:   hold Z = wheel, W/A/S/D or arrows (two at once = diagonals) or 1-8 = pick, Q/E = page, release = start, X = stop.
-- Walking emotes: hold forward while one plays = walk with it, let go = dance on the spot, any other direction = stop.
-- NPC sync: # on the keyboard, R3 on the controller = nearby people join in; again while only they dance = stop.
-- NPCs only: ] on the keyboard = nearby people do the emote without the player (the last one played, or the one picked while
-- the wheel is open); again = stop.

local EMOTES = {}
for _, f in ipairs({ --LISTS-- }) do -- several files: VISE loads no script over 256 KB
    for _, m in ipairs(require(f)) do EMOTES[#EMOTES + 1] = m end
end

local TRAVERSAL = true -- walking emotes keep going while you walk forward; false = walking cancels every emote
local SLOTS = 8
local bySlot, pages = {}, 1
for _, m in ipairs(EMOTES) do
    bySlot[m.slot] = m
    pages = math.max(pages, m.slot // SLOTS + 1)
end

local W = {
    open = false, padMode = false, page = 0, sel = -1,
    px = 0, py = 0, pz = 0, now = 0, dt = 1 / 60,
}

local function log(s) vise.log("emotewheel: " .. s) end
local function status(s) log(s) end -- nothing on screen, only in vise.log

-- ---- settings: scripts\\lib\\emotewheel_settings.luau, written like an .ini (VISE scripts can only read files through require) ----
local CFG = { general = {}, controller = {}, keyboard = {}, emotespeed = {} }
do
    local ok, ini = pcall(require, "emotewheel_settings")
    if not ok or type(ini) ~= "string" then log("no settings file, using the normal settings (" .. tostring(ini) .. ")"); ini = "" end
    local sec = CFG.general
    for line in string.gmatch(ini, "[^\r\n]+") do
        line = string.match(line, "^%s*(.-)%s*$")
        local head = string.match(line, "^%[(.-)%]$")
        if head then head = string.lower(head); CFG[head] = CFG[head] or {}; sec = CFG[head]
        elseif string.sub(line, 1, 1) ~= ";" then
            local k, v = string.match(line, "^(.-)%s*=%s*(.*)$")
            if k then
                v = string.match(v, "^(.-)%s+;.*$") or v -- a remark behind the value
                sec[string.gsub(string.lower(k), "[^%w]", "")] = v
            end
        end
    end
end
local function cfgNum(k, d, lo, hi) return math.clamp(tonumber(CFG.general[k]) or d, lo, hi) end
local function cfgOn(k, d) local v = string.upper(CFG.general[k] or ""); if v == "" then return d end return not (v == "OFF" or v == "0" or v == "NO" or v == "FALSE") end
local SET = { music = cfgOn("music", true), volume = cfgNum("volume", 100, 0, 100) / 100, speed = cfgNum("speed", 100, 10, 300) / 100, combo = cfgNum("combotime", 2000, 200, 10000),
    radius = cfgNum("npcradius", 30, 1, 200), max = math.floor(cfgNum("npcmax", 20, 1, 60)), story = cfgOn("npcstorypeds", true) }
local function speedOf(m) -- of one emote
    local v = tonumber(CFG.emotespeed[(string.gsub(string.lower(m.name), "[^%w]", ""))] or CFG.emotespeed[m.id]); return v and math.clamp(v, 10, 300) / 100 or SET.speed
end

local failed = {}
local function call(name, sig, ...)
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        if not failed[name] then failed[name] = true; log(name .. " failed: " .. tostring(r[2])) end
        return nil
    end
    return table.unpack(r, 2, r.n)
end

local function playerPed() return call("PLAYER::PLAYER_PED_ID", "->h") end

-- ---- params of TASK::PLAY_ENTITY_SCRIPTED_ANIM ----
-- The game's own script library fills this struct (b6cb0ceb:0x173f5b); the game reads it at pointer + 8 (H), dictionary
-- and clip names are joaat hashes.
local H = 8
local function animParams(dict, clip, o)
    local b = buffer.create(0x98)
    buffer.writeu32(b, H + 0x00, dict)
    buffer.writeu32(b, H + 0x04, clip)
    buffer.writef32(b, H + 0x08, math.clamp(o.phase or 0, 0, 0.999))
    buffer.writef32(b, H + 0x0C, o.rate or 1.0) -- speed
    buffer.writef32(b, H + 0x10, 1.0)
    buffer.writef32(b, H + 0x18, o.blend or 0.3) -- blend in
    buffer.writef32(b, H + 0x1C, 0.3)            -- blend out
    buffer.writei32(b, H + 0x20, -1)             -- duration
    buffer.writeu32(b, H + 0x30, o.loop and 1 or 2) -- 1 = loop, 2 = hold the last frame
    buffer.writeu32(b, H + 0x38, 0)              -- layering: 0 = whole body
    buffer.writeu32(b, H + 0x40, 0)              -- IK flags
    buffer.writef32(b, H + 0x48, -1.0)
    return b
end

-- ---- the running emote ----
-- E.t0 = real time (ms, vise.time.clock) at which the emote began; everything (clips, music, NPCs) follows T = now - t0.
-- E.me = the player dances too (false = only the NPCs still do).
local E = nil
local crowd = {}
local function nowMs() return vise.time.clock() * 1000 end
local function T() return (nowMs() - E.t0) * E.rate end -- E.rate = speed setting
local function setT(t) E.t0 = nowMs() - t / E.rate end
-- Faces (Hurt Knee, Giggity): clips with the game's own face controls in a vanilla face dictionary no script uses.
local FACE = { dict = vise.joaat("face@face_human@marketing"), neutral = vise.joaat("mt_showgrill_normal") }
local function faceOn(ped, part, phase)
    if not E.m.face or not E.face then return end
    if E.m.ms.loop and part ~= "intro" then return end -- looping dances: first run with the intro, then faceTick
    if phase > 0.04 then return end -- a face clip always starts at its beginning: not for NPCs who join later or a resumed dance
    call("PED::PLAY_FACIAL_ANIM", "h,u32,u32->", ped, vise.joaat(E.m.face), FACE.dict)
end
local function faceOff(ped) -- stopped halfway: relax
    if not E or not E.m.face or not E.face or (E.m.ms.once and T() > E.m.ms.once - 300) then return end
    call("PED::PLAY_FACIAL_ANIM", "h,u32,u32->", ped, FACE.neutral, FACE.dict)
end
-- The game plants the feet on the ground and bends the knees to match. Sitting and floor dances (m.free) lift the
-- feet on purpose, so for those it is off while they run: 0 = off, 2 = normal.
local function legs(ped, mode)
    if E and E.m.free and ped then call("PED::SET_PED_LEG_IK_MODE", "h,i32->", ped, mode) end
end
-- a looping dance: the face clip of the loop once more every time the dance comes round
local function faceTick()
    if not E or not E.started or not E.face or not E.m.faceLoop then return end
    local n = math.floor((T() - (E.m.ms.intro or 0)) / E.m.ms.loop)
    if n < 0 then n = 0 end
    if E.faceRun == nil then E.faceRun = n end
    if n <= E.faceRun then return end
    E.faceRun = n; local clip = vise.joaat(E.m.faceLoop)
    local ped = E.me and playerPed(); if ped then call("PED::PLAY_FACIAL_ANIM", "h,u32,u32->", ped, clip, FACE.dict) end
    for h in pairs(crowd) do call("PED::PLAY_FACIAL_ANIM", "h,u32,u32->", h, clip, FACE.dict) end
end
local function playOn(ped, part, phase, blend)
    legs(ped, 0)
    faceOn(ped, part, phase)
    call("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,sbuf->", ped, animParams(E.dict, E.clip[part], { phase = phase, blend = blend, loop = part == "loop" or part == "move", rate = E.rate }))
end
-- which clip belongs to time t, and how far into it (0..1)
local function partAt(t, moving)
    local ms = E.m.ms
    if ms.once then return "once", t / ms.once end
    local i = ms.intro or 0
    if moving then return "move", (math.max(0, t - i) % ms.move) / ms.move end
    if t < i then return "intro", t / i end
    return "loop", ((t - i) % ms.loop) / ms.loop
end

-- ---- music: positioned at the player with the listener on top of it = plain stereo ----
-- VISE can't pause or seek: a pause stops the sound, resuming plays the file that starts at the last resume point
-- (music\<id>\loop_rK.opus = from K * step seconds) and the dance goes back by the same bit, so both stay together.
local S = nil -- { id, kind = "intro"|"loop", t0 = when second 0 of this pass was }
local function stopMusic()
    if S and S.id then vise.audio.stop(S.id) end
    S = nil
end
local function playMusic(kind, k)
    stopMusic()
    local m, mu = E.m, E.m.music[kind]; if not mu or not SET.music then return end
    k = math.clamp(k or 0, 0, mu[3])
    local path = "emotewheel/" .. m.id .. "/" .. kind .. (k > 0 and ("_r" .. k .. ".opus") or ".wav")
    local id = vise.audio.play_at(path, W.px, W.py, W.pz, { volume = SET.volume, near = 1000, far = 2000 })
    if not id then log("could not play " .. path) end
    S = { id = id, kind = kind, t0 = nowMs() - k * mu[2] * 1000 }
end
local function musicTick()
    if not E or not E.started or not S then return end
    vise.audio.listener(W.px, W.py, W.pz, 0)
    if not S.id then return end
    vise.audio.move(S.id, W.px, W.py, W.pz)
    if vise.audio.playing(S.id) then return end
    if E.m.ms.once then S = nil
    elseif E.m.music.loop then playMusic("loop")
    else S = nil end -- intro sound only: keep dancing without music
end

-- ---- NPCs ----
local NPC_RADIUS, NPC_MAX = SET.radius, SET.max
local function crowdCount() local n = 0; for _ in pairs(crowd) do n += 1 end; return n end
local function releaseNpc(h)
    crowd[h] = nil
    if not call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) then return end
    if E then faceOff(h); legs(h, 2); call("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", h, E.dict, E.clip[E.npcPart or "loop"] or 0, 0.25) end
    call("PED::SET_PED_KEEP_TASK", "h,b->", h, false)
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
end
local function releaseCrowd() for h in pairs(table.clone(crowd)) do releaseNpc(h) end end

local function endEmote(why)
    if not E then return end
    log("stop " .. E.m.name .. " (" .. why .. ")")
    if E.me and E.started then
        local ped = playerPed()
        if ped then faceOff(ped); legs(ped, 2) end
        if ped and E.part and E.clip[E.part] then call("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", ped, E.dict, E.clip[E.part], 0.25) end
    end
    releaseCrowd(); stopMusic(); E = nil
end
-- the player stops; synced NPCs keep going (R3 / # stops them)
local function stopEmote(why)
    if not E then return end
    if E.me and E.started and next(crowd) then
        local ped = playerPed()
        if ped then faceOff(ped); legs(ped, 2); call("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", ped, E.dict, E.clip[E.part], 0.25) end
        E.me = false; E.moving = false
        log("player stopped (" .. why .. "), " .. crowdCount() .. " NPCs keep dancing")
    else endEmote(why) end
end
local function startEmote(m, npcOnly)
    endEmote("next emote")
    W.last = m; W.moveArmed = false
    if not m.dict then status(m.name .. ": no dance in the game files", 4000); return end
    local clip = {}
    for k, n in pairs(m.clips) do clip[k] = vise.joaat(n) end
    E = { m = m, dict = vise.joaat(m.dict), clip = clip, t0 = nowMs(), asked = nowMs(), started = false, me = not npcOnly, rate = speedOf(m) }
    status(m.name, 3000)
end

-- put everybody on the clip that belongs to the current time
local function applyAll(blend)
    local part, ph = partAt(T()); E.npcPart = part
    for h in pairs(crowd) do playOn(h, part, ph, blend) end
    if E.moving then part, ph = partAt(T(), true) end
    E.part = part; E.partAt = nowMs()
    if E.me then local ped = playerPed(); if ped then playOn(ped, part, ph, blend) end end
end
-- only the player changes clip (standing <-> walking), the synced NPCs keep dancing where they are
local function applyMe(blend)
    local ped = playerPed(); if not ped or not E.me then return end
    local part, ph = partAt(T(), E.moving)
    E.part = part; E.partAt = nowMs(); E.ph = nil; E.phAt = nil
    playOn(ped, part, ph, blend)
end
local function animTick()
    if not E then return end
    if not E.started then
        if E.m.face and not E.face then -- the face has up to 1.5 s to load, then the dance starts without it
            E.face = call("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", FACE.dict)
            if not E.face then
                call("STREAMING::REQUEST_ANIM_DICT", "u32->", FACE.dict)
                if nowMs() - E.asked < 1500 then call("STREAMING::REQUEST_ANIM_DICT", "u32->", E.dict); return end
            end
        end
        if call("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", E.dict) then
            E.started = true; E.t0 = nowMs(); applyAll(0.3)
            if E.m.music.intro then playMusic("intro") elseif E.m.music.loop then playMusic("loop") end
            log(string.format("dance %s started (%s)", E.m.name, E.part))
        elseif nowMs() - E.asked > 5000 then status(E.m.name .. ": the dance did not load"); endEmote("did not load")
        else call("STREAMING::REQUEST_ANIM_DICT", "u32->", E.dict) end
        return
    end
    local t = T(); faceTick()
    if E.m.face and E.me and not E.faceLog and t > 700 then
        E.faceLog = true
        log(string.format("face: dictionary loaded %s, clip playing %s", tostring(E.face), tostring(E.face and call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", playerPed(), FACE.dict, vise.joaat(E.m.face), 1))))
    end
    if E.m.ms.once and t >= E.m.ms.once then endEmote("finished"); return end
    if E.part == "intro" and t >= E.m.ms.intro then applyAll(0.0); log("loop started") end
    if not E.me then
        if not next(crowd) then endEmote("no NPCs left") end
        return
    end
    if E.rate ~= 1 and not E.rateAt and t > 1500 and t < E.m.ms[E.part] + (E.m.ms.intro or 0) - 1500 then -- does the game really play it at that speed?
        local q = call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", playerPed(), E.dict, E.clip[E.part]); local _, want = partAt(t, E.moving)
        E.rateAt = true; if q then log(string.format("speed %.0f: the dance is at %.3f, should be at %.3f", E.rate * 100, q, want)) end
    end
    if nowMs() - E.partAt > 1000 then
        local ped = playerPed(); if not ped then return end
        if call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", ped, E.dict, E.clip[E.part], 3) then E.seen = true; E.off = nil
        else
            E.off = E.off or nowMs()
            if nowMs() - E.off > 400 then stopEmote(E.seen and "dance interrupted" or "dance never started") end
        end
    end
end

-- ---- pause: the game's scripts stand still (or the clip does) -> the music waits too ----
local P = nil -- { t = emote time, kind, pos } while paused
local function pauseEmote(how)
    if P or not E or not E.started then return end
    local t = T()
    P = { t = t, kind = S and S.kind, pos = S and (nowMs() - S.t0) or 0, how = how }
    if S and S.id then vise.audio.stop(S.id) end
    S = nil
end
local function resumeEmote()
    local p = P; P = nil
    if not p or not E then return end
    local back = 0
    if p.kind then
        local mu = E.m.music[p.kind]
        local k = math.clamp(math.floor(p.pos / (mu[2] * 1000)), 0, mu[3])
        back = math.max(0, p.pos - k * mu[2] * 1000)
        playMusic(p.kind, k)
    end
    setT(math.max(0, p.t - back * E.rate))
    applyAll(0.1)
    log(string.format("resumed after a pause (%s) at %.1f s, %.1f s back", p.how, (p.t - back * E.rate) / 1000, back / 1000))
end
local lastTick, lastFlag = nil, nil
local function pauseTick()
    local c = nowMs(); local gap = lastTick and c - lastTick or 0; lastTick = c
    W.real = c
    if gap > 300 and c - (W.hitchAt or -9e9) > 200 then W.hitchAt = c; log(string.format("the game stood still for %.2f s (%s)", gap / 1000, E and E.m.name or "no emote")) end
    local f = call("MISC::_GET_PAUSE_STATE_FLAGS", "->i32")
    if f ~= lastFlag then log("pause flags " .. tostring(lastFlag) .. " -> " .. tostring(f)); lastFlag = f end
    if P and P.how == "menu" then resumeEmote(); return true end
    if not P and gap > 400 and E and E.started then applyAll(0.15) end -- a hitch held the clip back, the music ran on
    if W.open and E then E.phAt = c end
    if E and E.started and E.me and not W.open and E.seen then
        -- scripts still running but the clip stands still = paused as well
        local ped = playerPed()
        local ph = ped and call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", ped, E.dict, E.clip[E.part])
        if ph then
            if P and not call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", ped, E.dict, E.clip[E.part], 3) then
                P = nil; endEmote("dance interrupted"); return true
            end
            if ph ~= E.ph then E.ph = ph; E.phAt = c; if P then resumeEmote(); return true end
            elseif not P and E.phAt and c - E.phAt > 350 and ph > 0.001 and ph < 0.99 then pauseEmote("clip stands still") end
        end
    end
    return P ~= nil
end

-- ---- NPC sync: # on the keyboard, R3 (right stick click) on the controller ----
local function nearbyPeds()
    local me = playerPed(); if not me then return {} end
    local b = buffer.create(0x400)
    local ok, err = pcall(vise.native.call, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", me, b, 0) -- 0 as the game's scripts pass
    if not ok then log("nearby peds: " .. tostring(err)); return {} end
    if not W.npcLogged then
        local t = {}
        for k = 0, 7 do t[#t + 1] = string.format("%08X", buffer.readu32(b, k * 4)) end
        log("nearby peds: raw " .. table.concat(t, " "))
    end
    local lo, hi = buffer.readu32(b, 0), buffer.readu32(b, 4)
    local addr = hi * 4294967296 + lo
    local head = addr > 0 and vise.memory.read(string.format("0x%X%08X", hi, lo), 0x28) or nil
    if not head then log(string.format("nearby peds: no list (0x%X%08X)", hi, lo)); return {} end
    local n, size = buffer.readu32(head, 8), buffer.readu32(head, 0x10)
    if not W.npcLogged then W.npcLogged = true; log(string.format("nearby peds: %d in the list, element size %d", n, size)) end
    if size ~= 16 or n > 1000 then log(string.format("nearby peds: unexpected list (count %d, size %d)", n, size)); return {} end
    local out = {}
    for i = 0, math.min(n, 250) - 1 do
        local a = lo + 0x28 + i * 16
        local e = vise.memory.read(string.format("0x%X%08X", hi + math.floor(a / 4294967296), a % 4294967296), 16)
        if e then local h = buffer.readstring(e, 0, 16); if h ~= me and vise.native.handle_valid(h) then out[#out + 1] = h end end
    end
    return out
end
-- where the dance is right now: the player's own clip is the clock (it starts a moment after the order), else the time
local function danceAt()
    local part, ph = partAt(T())
    if E.me and E.part == part then
        local ped = playerPed(); local q = ped and call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", ped, E.dict, E.clip[part])
        if q and q > 0 then ph = q end
    end
    return part, ph
end
-- whatever the NPC is doing (sitting, phoning, smoking ...) ends this very moment, without its way out: else they start late
local function cutShort(h)
    call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", h, false, true)
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
end
local function addCrowd()
    local c, skip = {}, { far = 0, animal = 0, dead = 0, vehicle = 0, story = 0 }
    for _, h in ipairs(nearbyPeds()) do
        if not crowd[h] and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) then
            local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            local d = x and math.sqrt((x - W.px) ^ 2 + (y - W.py) ^ 2 + (z - W.pz) ^ 2) or 999
            if d > NPC_RADIUS then skip.far += 1
            elseif not call("PED::IS_PED_HUMAN", "h->b", h) then skip.animal += 1
            elseif call("ENTITY::IS_ENTITY_DEAD", "h->b", h) then skip.dead += 1
            elseif call("PED::IS_PED_IN_ANY_VEHICLE", "h,i32,i32,i32->b", h, 0, 0, 1) then skip.vehicle += 1
            elseif not SET.story and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) then skip.story += 1
            else c[#c + 1] = { d, h } end
        end
    end
    table.sort(c, function(a, b) return a[1] < b[1] end)
    local n = crowdCount(); local part, ph
    if E.started then part, ph = danceAt() end
    local added = 0
    for _, v in ipairs(c) do
        if n >= NPC_MAX then break end
        local h = v[2]; n += 1; added += 1
        crowd[h] = { retry = nowMs() + 250, tries = 0, sync = 0 }
        cutShort(h)
        if part then playOn(h, part, ph, 0.12) end
        call("PED::SET_PED_KEEP_TASK", "h,b->", h, true)
    end
    log(string.format("npc sync: %d added (skipped: %d beyond %d m, %d animals, %d dead, %d in vehicles, %d story characters)", added, skip.far, NPC_RADIUS, skip.animal, skip.dead, skip.vehicle, skip.story))
    return added
end
local function npcSync()
    if E and not E.me then endEmote("npc sync off"); status("NPC sync off"); return end
    local m = E and E.m or W.last
    if not m then status("NPC sync: play an emote first"); return end
    if not E then startEmote(m) end
    if not E then return end
    local n = addCrowd()
    status(string.format("NPC sync: %s, %d NPC%s", m.name, crowdCount(), crowdCount() == 1 and "" or "s"))
    if n == 0 and crowdCount() == 0 then status("NPC sync: nobody close enough") end
end
-- ] : only the NPCs. m = emote picked on the open wheel, else the running one, else the last one.
local function npcOnly(m)
    if not m and E and not E.me then endEmote("npc only off"); return end
    m = m or E and E.m or W.last
    if not m then log("npc only: pick an emote first"); return end
    if not E or E.m ~= m then
        startEmote(m, true); if not E then return end
        if addCrowd() == 0 then endEmote("nobody close enough") else log("npc only: " .. m.name .. ", " .. crowdCount() .. " NPCs") end
        return
    end
    addCrowd()
    if not E.me then return end
    if next(crowd) then stopEmote("npc only") else log("npc only: nobody close enough") end
end
local crowdAt = 0
local function crowdTick()
    if not E or not E.started or not next(crowd) or nowMs() - crowdAt < 250 then return end
    crowdAt = nowMs()
    local clip, loops = E.clip[E.npcPart], E.npcPart == "loop"
    local part, want = danceAt(); local dur = E.m.ms[part] or 1000
    for h, c in pairs(table.clone(crowd)) do
        local gone = not call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) or call("ENTITY::IS_ENTITY_DEAD", "h->b", h)
        if not gone then
            local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            gone = not x or (x - W.px) ^ 2 + (y - W.py) ^ 2 + (z - W.pz) ^ 2 > 80 * 80
        end
        if gone then releaseNpc(h)
        elseif nowMs() - E.partAt > 300 and nowMs() > c.retry then
            if not call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", h, E.dict, clip, 3) then
                c.tries += 1; c.retry = nowMs() + (c.tries < 4 and 300 or 1500)
                if c.tries > 14 then releaseNpc(h) else cutShort(h); playOn(h, part, want, 0.1) end
            elseif part == E.npcPart and nowMs() > c.sync then -- in step with the player? more than 0.1 s off = put right
                local q = call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", h, E.dict, clip)
                local off = q and q - want or 0; if loops then off = (off + 0.5) % 1 - 0.5 end
                if math.abs(off) * dur > 100 and want < 0.97 then
                    c.sync = nowMs() + 1500; playOn(h, part, want, 0.15)
                    if not c.told then c.told = true; log(string.format("npc sync: one was %.2f s off, put right", off * dur / 1000)) end
                end
            end
        end
    end
end

-- ---- input ----
-- The controller goes through VODKA to the game, VISE's own pad reader sees none ("connected false") -> read the
-- game's controls: PAD::IS_CONTROL_PRESSED(0, hash) with the hashes VISE's ui_kit_game uses (game menu / script pad /
-- frontend families), axes with PAD::GET_CONTROL_NORMAL.
local PAD = {} -- button -> the controls it shows up as (menu, script and frontend family)
for b, names in pairs({ DPAD_UP = "GAME_MENU_UP SCRIPT_PAD_UP FRONTEND_UP", DPAD_DOWN = "GAME_MENU_DOWN SCRIPT_PAD_DOWN FRONTEND_DOWN", DPAD_LEFT = "GAME_MENU_LEFT SCRIPT_PAD_LEFT FRONTEND_LEFT",
    DPAD_RIGHT = "GAME_MENU_RIGHT SCRIPT_PAD_RIGHT FRONTEND_RIGHT", LB = "GAME_MENU_TAB_LEFT SCRIPT_LB FRONTEND_LB", RB = "GAME_MENU_TAB_RIGHT SCRIPT_RB FRONTEND_RB", LT = "SCRIPT_LT FRONTEND_LT GAME_MENU_TAB_LEFT_SECONDARY",
    RT = "SCRIPT_RT FRONTEND_RT GAME_MENU_TAB_RIGHT_SECONDARY", LS = "SCRIPT_LS FRONTEND_LS GAME_MENU_LS", RS = "LOOK_BEHIND SCRIPT_RS GAME_MENU_RS", A = "SCRIPT_RDOWN FRONTEND_RDOWN", B = "SCRIPT_RRIGHT FRONTEND_RRIGHT",
    X = "SCRIPT_RLEFT FRONTEND_RLEFT", Y = "SCRIPT_RUP FRONTEND_RUP", BACK = "SCRIPT_SELECT FRONTEND_SELECT" }) do
    PAD[b] = {}; for n in string.gmatch(names, "%S+") do table.insert(PAD[b], vise.joaat("INPUT_" .. n)) end
end
local ALIAS = { L1 = "LB", R1 = "RB", L2 = "LT", R2 = "RT", L3 = "LS", R3 = "RS", CROSS = "A", CIRCLE = "B", SQUARE = "X", TRIANGLE = "Y", TOUCHPAD = "BACK", SHARE = "BACK", SELECT = "BACK", VIEW = "BACK" }
local VK = { TAB = 0x09, CAPSLOCK = 0x14, SHIFT = 0x10, LSHIFT = 0xA0, RSHIFT = 0xA1, CTRL = 0x11, LCTRL = 0xA2, RCTRL = 0xA3, ALT = 0x12, LALT = 0xA4, RALT = 0xA5, SPACE = 0x20, ENTER = 0x0D, BACKSPACE = 0x08,
    INSERT = 0x2D, DELETE = 0x2E, HOME = 0x24, END = 0x23, PAGEUP = 0x21, PAGEDOWN = 0x22, UP = 0x26, DOWN = 0x28, LEFT = 0x25, RIGHT = 0x27, MOUSE3 = 0x04, MOUSE4 = 0x05, MOUSE5 = 0x06,
    ["`"] = 0xDF, ["-"] = 0xBD, ["="] = 0xBB, ["["] = 0xDB, ["]"] = 0xDD, [";"] = 0xBA, ["'"] = 0xC0, ["#"] = 0xDE, [","] = 0xBC, ["."] = 0xBE, ["/"] = 0xBF, ["\\"] = 0xDC }
for k = 0, 25 do VK[string.char(65 + k)] = 65 + k end
for k = 0, 9 do VK[tostring(k)] = 48 + k; VK["NUMPAD" .. k] = 0x60 + k end
for k = 1, 24 do VK["F" .. k] = 0x6F + k end
-- a bind: { pad, kind = "one" | "combo" | "seq", { name, hashes or key code }, ... }
local function readBind(sec, key, usual, pad)
    local v = string.upper(string.gsub(sec[string.lower(key)] or usual, "%s", "")); if v == "" then v = usual end
    if v == "NONE" then return nil end
    local b = { pad = pad, kind = string.find(v, ">", 1, true) and "seq" or string.find(v, "+", 1, true) and "combo" or "one" }
    for n in string.gmatch(v, b.kind == "seq" and "[^>]+" or "[^+]+") do
        local real = ALIAS[n] or n; local c = nil
        if pad then c = PAD[real] or string.sub(n, 1, 6) == "INPUT_" and { vise.joaat(n) } or nil else c = VK[n] or tonumber(string.match(n, "^VK_(%x%x)$") or "", 16) end
        if not c then log("settings: don't know the " .. (pad and "button" or "key") .. " \"" .. n .. "\" (" .. key .. "), using " .. usual); return usual ~= v and usual ~= "NONE" and readBind({}, key, usual, pad) or nil end
        b[#b + 1] = { (string.gsub(n, "_", " ")), c, real }
    end
    if b.kind ~= "one" and #b < 2 then b.kind = "one" end
    return #b > 0 and b or nil
end
local BIND = {}
do
    local told = {}
    for _, d in ipairs({ { "pad", CFG.controller, true, { Open = "DPAD_LEFT", PagePrev = "LB", PageNext = "RB", NpcSync = "RS" } }, { "key", CFG.keyboard, false, { Open = "Z", PagePrev = "Q", PageNext = "E", NpcSync = "#", NpcOnly = "]", Stop = "X" } } }) do
        BIND[d[1]] = {}
        for _, k in ipairs({ "Open", "Open2", "PagePrev", "PageNext", "PagePrev2", "PageNext2", "NpcSync", "NpcOnly", "Stop" }) do
            local b = readBind(d[2], k, d[4][k] or "NONE", d[3]); BIND[d[1]][k] = b
            if b then local n = {}; for i, x in ipairs(b) do n[i] = x[1] end; told[#told + 1] = d[1] .. " " .. k .. "=" .. table.concat(n, b.kind == "seq" and ">" or "+") end
        end
    end
    log("binds: " .. table.concat(told, ", "))
    log(string.format("settings: music %s, volume %.0f, speed %.0f, npcs %d within %.0f m, story characters %s", SET.music and "on" or "off", SET.volume * 100, SET.speed * 100, SET.max, SET.radius, SET.story and "on" or "off"))
end
local MOVE_LR, MOVE_UD = 0x4D8FB4C1, 0xFDA83190
-- control ids are joaat of the GTA V-style names (checked: INPUT_MOVE_LR, INPUT_FRONTEND_LEFT ... match VISE's table)
local LOOK_LR, LOOK_UD = vise.joaat("INPUT_LOOK_LR"), vise.joaat("INPUT_LOOK_UD")
-- mouse: the look axes move a virtual pointer on the wheel (camera locked while the wheel is open)
-- Mouse: VISE has no mouse API and the game's look controls read 0 here -> the wheel follows the CAMERA: how far
-- the mouse turned it since the wheel opened (yaw right = +x, pitch up = +y), as the RDR2 wheel does.
-- Three sources, whichever moved most since the wheel opened: gameplay camera, rendered camera, and the look controls
-- added up. mouseDiag (one log line per keyboard wheel use) says what each of them did.
local function rotOf(name)
    local ok, rx, _ry, rz = pcall(vise.native.call, name, "i32->v3", 2)
    if not ok or type(rx) ~= "number" or type(rz) ~= "number" then return nil end
    return rx, rz
end
local function wrapPi(d)
    while d > math.pi do d -= 2 * math.pi end
    while d < -math.pi do d += 2 * math.pi end
    return d
end
local function camDelta(key, name)
    local rx, rz = rotOf(name)
    if not rx then return 0, 0 end
    local c = W.cam0[key]
    if not c then W.cam0[key] = { rx, rz }; return 0, 0 end
    return -wrapPi(rz - c[2]) / 0.2, (rx - c[1]) / 0.12
end
local function pickFromMouse()
    W.cam0 = W.cam0 or { lx = 0, ly = 0, max = { 0, 0, 0 } }
    local c = W.cam0
    local ax, ay = camDelta("g", "CAMERA::GET_GAMEPLAY_CAM_ROT")
    local bx, by = camDelta("f", "CAMERA::GET_FINAL_RENDERED_CAM_ROT")
    c.lx += (call("PAD::GET_CONTROL_UNBOUND_NORMAL", "i32,u32->f32", 0, LOOK_LR) or 0) * 0.5
    c.ly -= (call("PAD::GET_CONTROL_UNBOUND_NORMAL", "i32,u32->f32", 0, LOOK_UD) or 0) * 0.5
    local best, r = nil, 0.35
    for i, v in ipairs({ { ax, ay }, { bx, by }, { c.lx, c.ly } }) do
        local l = math.sqrt(v[1] * v[1] + v[2] * v[2])
        if l > c.max[i] then c.max[i] = l end
        if l > r then best, r = v, l end
    end
    if best then
        local ang = math.deg(math.atan2(best[1], best[2])); if ang < 0 then ang += 360 end
        W.sel = math.floor((ang + 22.5) / 45) % SLOTS
    end
end
local function mouseDiag()
    local c = W.cam0
    if c and not W.padMode then log(string.format("mouse: gameplay cam %.2f, rendered cam %.2f, look controls %.2f (picks above 0.35)", c.max[1], c.max[2], c.max[3])) end
end
local function gamePressed(list)
    for _, h in ipairs(list) do
        if call("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h) then return true end
    end
    return false
end
-- the arrow keys reach the game as D-pad buttons, so an arrow that is held is not the controller
local ARROW = { DPAD_UP = "UP", DPAD_DOWN = "DOWN", DPAD_LEFT = "LEFT", DPAD_RIGHT = "RIGHT" }
local function held(b, i)
    local x = b[i]
    if not b.pad then return vise.input.is_key_down(x[2]) end
    if vise.input.pad_connected() and PAD[x[3]] and vise.input.pad_is_down(x[3]) then return true end
    return not (ARROW[x[3]] and vise.input.is_down(ARROW[x[3]])) and gamePressed(x[2])
end
local prompt = nil -- second half of a sequence bind that is being waited for
local function bindTick(b) -- once per tick and bind: b.on = held, b.just = this moment
    if not b then return end
    local was = b.on; local last = held(b, #b); local rise = last and not b.last; b.last = last
    if b.kind == "one" then b.on = last
    elseif b.kind == "combo" then
        local all = true; for i = 1, #b - 1 do if not held(b, i) then all = false end end
        b.on = last and (was or (rise and all))
    else
        local first = held(b, 1); if first and not b.first then b.till = nowMs() + SET.combo end; b.first = first
        local wait = b.till and nowMs() < b.till; if b == BIND.pad.Open or b == BIND.key.Open or b == BIND.pad.Open2 or b == BIND.key.Open2 then if wait and not last then prompt = b elseif prompt == b then prompt = nil end end
        b.on = last and (was or (rise and wait)); if b.on then b.till = nil end
    end
    b.just = b.on and not was
end
local function bindsTick() for _, d in pairs(BIND) do for _, b in pairs(d) do bindTick(b) end end end
local function pressedNow(k) local a, b = BIND.pad[k], BIND.key[k]; return a and a.just or b and b.just or false end
local function wheelKeyDown()
    for _, k in ipairs({ "Open", "Open2" }) do -- a second button can open the wheel too
        if BIND.key[k] and BIND.key[k].on then W.padMode = false; return true end
        if BIND.pad[k] and BIND.pad[k].on then W.padMode = true; return true end
    end
    return false
end
local stickLogged = false
-- the right stick shows up under several control families; the camera's own (LOOK) is off while the wheel is open
local RIGHT_X = { vise.joaat("INPUT_SCRIPT_RIGHT_AXIS_X"), vise.joaat("INPUT_FRONTEND_RIGHT_AXIS_X"), LOOK_LR }
local RIGHT_Y = { vise.joaat("INPUT_SCRIPT_RIGHT_AXIS_Y"), vise.joaat("INPUT_FRONTEND_RIGHT_AXIS_Y"), LOOK_UD }
local function strongest(list)
    local best = 0
    for _, h in ipairs(list) do
        for _, n in ipairs({ "PAD::GET_CONTROL_NORMAL", "PAD::GET_CONTROL_UNBOUND_NORMAL" }) do
            local v = call(n, "i32,u32->f32", 0, h) or 0
            if math.abs(v) > math.abs(best) then best = v end
        end
    end
    return math.clamp(best, -1, 1)
end
local function pickFromStick()
    local x, y = strongest(RIGHT_X), -strongest(RIGHT_Y)
    if not stickLogged and (math.abs(x) > 0.3 or math.abs(y) > 0.3) then stickLogged = true; log(string.format("stick reads x %.2f y %.2f", x, y)) end
    if x * x + y * y < 0.35 then return end
    local a = math.deg(math.atan2(x, y)) -- 0 = up, clockwise
    if a < 0 then a += 360 end
    W.sel = math.floor((a + 22.5) / 45) % SLOTS
end
-- walking cancels the emote: WASD or the left stick. The stick also picks on the wheel, so it has to come back to the
-- middle once before it counts (moveArmed).
local function wantsToMove() -- -> moving?, right, forward
    local d = function(k) return vise.input.is_down(k) and 1 or 0 end
    local x, y = d("D") - d("A"), d("W") - d("S")
    if x ~= 0 or y ~= 0 or d("W") + d("A") + d("S") + d("D") > 0 then return true, x, y end
    x = call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, MOVE_LR) or 0
    y = -(call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, MOVE_UD) or 0)
    return x * x + y * y > 0.35 * 0.35, x, y
end
-- walking emotes: holding forward plays the emote's walking clip, whose mover carries her forward; the camera (and the
-- stick, up to 60 degrees to either side) steers. If the clip doesn't move her, her speed is set by hand instead.
local function walkTick(mv, x, y)
    local ped = playerPed(); if not ped then return end
    local c = nowMs()
    if not mv then
        if E.moving then
            E.still = E.still or c
            if c - E.still > 150 then
                E.moving = false; E.still = nil; applyMe(0.2)
                if E.byHand then call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", ped, 0, 0, 0) end
                log("walking emote: standing loop")
            end
        end
        return
    end
    E.still = nil
    local _, yaw = rotOf("CAMERA::GET_GAMEPLAY_CAM_ROT")
    local h = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or 0
    local want = wrapPi((yaw or h) - math.atan2(x, y))
    if not E.moving then
        E.moving = true
        if E.part == "intro" then
            setT(E.m.ms.intro) -- walking skips the intro, for the music as well
            if S and S.kind == "intro" and E.m.music.loop then playMusic("loop") end
            applyAll(0.2)
        else applyMe(0.2) end
        E.mx, E.my, E.mAt = W.px, W.py, c
        log(string.format("walking emote: walking (%.2f m/s, heading %.2f, camera %.2f)", E.m.speed, h, yaw or -99))
    end
    local d = wrapPi(want - h)
    if math.abs(d) > 0.01 then
        local s = 5 * W.dt -- radians per tick
        h = wrapPi(h + math.clamp(d, -s, s))
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, h)
    end
    if E.mAt and c - E.mAt > 1000 then
        local went = math.sqrt((W.px - E.mx) ^ 2 + (W.py - E.my) ^ 2) / ((c - E.mAt) / 1000)
        local slow = went < E.m.speed * E.rate * 0.4
        if not E.checked or slow then log(string.format("walking emote: %.2f m/s (clip %.2f m/s, %s)", went, E.m.speed, E.byHand and "by hand" or "by the clip")) end
        if slow and not E.byHand then E.byHand = true; log("walking emote: setting the speed by hand") end
        E.checked = true; E.mx, E.my, E.mAt = W.px, W.py, c
    end
    if E.byHand then
        local _, _, vz = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", ped, -1)
        call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", ped, -math.sin(h) * E.m.speed * E.rate, math.cos(h) * E.m.speed * E.rate, vz or 0)
    end
end
local function moveTick()
    if not E or not E.me or W.open then return end
    local mv, x, y = wantsToMove()
    if not W.moveArmed then W.moveArmed = not mv
    elseif TRAVERSAL and E.started and E.m.ms.move and (not mv or (y > 0 and math.abs(x) <= y * 1.75)) then walkTick(mv, x, y)
    elseif mv then stopEmote("walking") end
end
-- The game's own use of the buttons (L1 = draw / put away the weapon, weapon wheel, R1 = cover, shooting, jumping ...) is off while the
-- wheel is open, and after that until both are up again (the holster button works on letting go).
local HANDS_OFF = {}
for _, n in ipairs({ "TOGGLE_HOLSTER", "OPEN_WHEEL_MENU", "SELECT_ITEM_WHEEL", "SELECT_NEXT_WHEEL", "SELECT_NEXT_WEAPON", "SELECT_PREV_WEAPON",
    "NEXT_WEAPON", "PREV_WEAPON", "QUICK_EQUIP_ITEM", "QUICK_USE_ITEM", "WEAPON_SPECIAL", "WEAPON_SPECIAL_TWO", "COVER", "COVER_TRANSITION",
    "SWITCH_SHOULDER", "SWITCH_FIRING_MODE", "DROP_WEAPON", "ATTACK", "AIM", "ACCURATE_AIM", "MELEE_ATTACK", "MELEE_ATTACK_LIGHT", "MELEE_ATTACK_HEAVY", "MELEE_BLOCK", "MELEE_GRAPPLE",
    "MELEE_GRAPPLE_ATTACK", "JUMP", "DUCK", "DIVE", "RELOAD", "ENTER", "PICKUP", "PHONE", "DETONATE", "SPECIAL_ABILITY", "SPECIAL_ABILITY_ACTION", "REVEAL_HUD", "NEXT_CAMERA", "INTERACT_LOCKON" }) do HANDS_OFF[#HANDS_OFF + 1] = vise.joaat("INPUT_" .. n) end
local function handsOff()
    local page = false
    if W.offUntil then for _, k in ipairs({ "PagePrev", "PageNext", "PagePrev2", "PageNext2" }) do local b = BIND.pad[k]; if b and b.last then page = true end end end
    if W.open or page then W.offUntil = nowMs() + 300
    elseif not W.offUntil then return
    elseif nowMs() > W.offUntil then W.offUntil = nil; return end
    for _, h in ipairs(HANDS_OFF) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, true) end
    if W.open and W.padMode then -- the right stick picks, so it does not turn the camera
        for _, h in ipairs({ LOOK_LR, LOOK_UD }) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, true) end
    end
end

local function inputTick()
    bindsTick()
    local down = wheelKeyDown()
    if down and not W.open then
        W.open = true; W.npcPicked = false; W.sel = -1; W.lastSel = -1; W.vx = 0; W.vy = 0; W.cam0 = nil
        log("wheel opened (" .. (W.padMode and "controller" or "keyboard") .. ", page " .. (W.page + 1) .. ")")
    elseif W.open and not down then
        W.open = false
        call("MISC::SET_TIME_SCALE", "f32->", 1.0)
        mouseDiag()
        local m = W.sel >= 0 and bySlot[W.page * SLOTS + W.sel] or nil
        log("wheel closed, slot " .. W.sel .. " -> " .. (m and m.name or "nothing"))
        if W.npcPicked then m = nil end -- ] already gave it to the NPCs
        if m then startEmote(m)
        end
    end
    if W.open then
        if W.padMode then
            pickFromStick()
        else
            pickFromMouse()
            for k = 1, SLOTS do if vise.input.just_pressed(tostring(k)) then W.sel = k - 1 end end
            -- direction keys: W/A/S/D (or arrows), two at once = the diagonal slots
            local dx = ((vise.input.is_down("D") or vise.input.is_down("RIGHT")) and 1 or 0) - ((vise.input.is_down("A") or vise.input.is_down("LEFT")) and 1 or 0)
            local dy = ((vise.input.is_down("W") or vise.input.is_down("UP")) and 1 or 0) - ((vise.input.is_down("S") or vise.input.is_down("DOWN")) and 1 or 0)
            if dx ~= 0 or dy ~= 0 then
                local a = math.deg(math.atan2(dx, dy)); if a < 0 then a += 360 end
                W.sel = math.floor((a + 22.5) / 45) % SLOTS
            end
        end
        if pressedNow("PagePrev") or pressedNow("PagePrev2") then W.page = (W.page - 1) % pages end
        if pressedNow("PageNext") or pressedNow("PageNext2") then W.page = (W.page + 1) % pages end
        if W.sel ~= W.lastSel then W.lastSel = W.sel; log("highlight slot " .. W.sel) end
    elseif E and pressedNow("Stop") then
        if E.me then stopEmote("stop key") else endEmote("stop key") end
    end
    if pressedNow("NpcSync") and not (W.open and W.padMode) then npcSync() end
    if pressedNow("NpcOnly") then
        if W.open then
            local m = W.sel >= 0 and bySlot[W.page * SLOTS + W.sel] or nil
            if m then W.npcPicked = true; npcOnly(m) end
        else npcOnly() end
    end
    handsOff()
end

-- ---- props ----
-- Fortnite's props sit in game models nobody misses (fortnite props patch: vases, trophies ...). Each one is created
-- once after loading, placed at the hand every tick from the prop's own motion track while its emote runs, and hidden otherwise.
-- h = model, bone, show/hide = ms, t = per clip part: base64 of i16 position*10000 xyz + quaternion*32767 xyzw at 30 Hz.
local PROPS = require("emotewheel_data") -- scripts\lib\emotewheel_data.luau (VISE loads no script over 256 KB)
local function unb64(s)
    local map, n = {}, 0
    for i = 1, 64 do map[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1 end
    local b = buffer.create(#s // 4 * 3)
    for i = 1, #s, 4 do
        local a, c, d, e = string.byte(s, i, i + 3)
        local v = map[a] * 262144 + map[c] * 4096 + (map[d] or 0) * 64 + (map[e] or 0)
        buffer.writeu8(b, n, v // 65536); buffer.writeu8(b, n + 1, v // 256 % 256); buffer.writeu8(b, n + 2, v % 256); n += 3
    end
    return b, #s // 4 * 3 // 14
end
local function qmat(x, y, z, w) -- rotation matrix, rows
    return { { 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w) }, { 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w) }, { 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y) } }
end
-- the game's order for attach rotations is found with a test turn the first time a prop appears: R = A(a) * B(b) * C(c)
local ORDERS = { { 3, 1, 2, 1 }, { 3, 2, 1, -1 }, { 1, 2, 3, 1 }, { 1, 3, 2, -1 }, { 2, 1, 3, -1 }, { 2, 3, 1, 1 } } -- axes, parity
local order, ordersKnown = ORDERS[1], false
local function eulerOf(m, o) -- -> rotation about x, y, z
    local a, b, c, e = o[1], o[2], o[3], o[4]
    local r = {}
    r[b] = math.asin(math.clamp(e * m[a][c], -1, 1))
    if math.abs(m[a][c]) > 0.99999 then r[a] = math.atan2(e * m[c][b], m[b][b]); r[c] = 0
    else r[a] = math.atan2(-e * m[b][c], m[c][c]); r[c] = math.atan2(-e * m[a][b], m[a][a]) end
    return r[1], r[2], r[3]
end
local function mulm(p, q)
    local r = { {}, {}, {} }
    for i = 1, 3 do for j = 1, 3 do r[i][j] = p[i][1] * q[1][j] + p[i][2] * q[2][j] + p[i][3] * q[3][j] end end
    return r
end
local function axisM(k, v) return qmat(k == 1 and math.sin(v / 2) or 0, k == 2 and math.sin(v / 2) or 0, k == 3 and math.sin(v / 2) or 0, math.cos(v / 2)) end
local function axesOf(h) -- an entity's axes in the world, as matrix columns
    local ox, oy, oz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, 0, 0, 0)
    if not ox then return nil end
    local m = { {}, {}, {} }
    for k = 1, 3 do
        local x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, k == 1 and 1 or 0, k == 2 and 1 or 0, k == 3 and 1 or 0)
        m[1][k], m[2][k], m[3][k] = x - ox, y - oy, z - oz
    end
    return m
end
local function transposeMul(p, q) return mulm({ { p[1][1], p[2][1], p[3][1] }, { p[1][2], p[2][2], p[3][2] }, { p[1][3], p[2][3], p[3][3] } }, q) end
local function attach(o, ped, bone, x, y, z, rx, ry, rz)
    call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", o, ped, bone, x, y, z, rx, ry, rz, false, false, false, false, 2)
end
-- Creating an object stops the whole game for about a second (the game's own props do it as well), no matter how many are
-- created at once. So all of them are made together once, shortly after loading, and then wait hidden under the ground.
local pool = { items = {}, phase = "wait", t0 = nowMs() }
for id, list in pairs(PROPS) do
    local n = {}
    for _, d in ipairs(list) do n[d.h] = (n[d.h] or 0) + 1 end
    for h, k in pairs(n) do
        local have = 0
        for _, it in ipairs(pool.items) do if it.h == h then have += 1 end end
        for _ = have + 1, k do pool.items[#pool.items + 1] = { h = h, hash = vise.mm3_64(h), tries = 0 } end
    end
end
table.sort(pool.items, function(a, b) return a.h < b.h end)
local active, cal = {}, nil -- props of the running emote; calibration state
local function exists(it) return it.o ~= nil and call("ENTITY::DOES_ENTITY_EXIST", "h->b", it.o) end
-- Unused props lie hidden and frozen deep under the player, attached to nobody: whatever is attached to a character shows up
-- when the game makes that character visible (switching between Jason and Lucia).
local function park(it)
    it.vis = false
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", it.o, false)
    call("ENTITY::DETACH_ENTITY", "h,b,b->", it.o, false, false)
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", it.o, false, false, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", it.o, true)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", it.o, W.px, W.py, W.pz - 25, false, false, true, -1.0)
end
local function unpark(it) call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", it.o, false) end
local function deleteProps()
    for _, it in ipairs(pool.items) do
        if exists(it) then
            call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", it.o, false)
            call("ENTITY::DETACH_ENTITY", "h,b,b->", it.o, false, true)
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", it.o, true, true)
            local b = buffer.create(16); buffer.writestring(b, 0, it.o, 16)
            call("ENTITY::DELETE_ENTITY", "buf->", b)
        end
        it.o = nil
    end
end
local function poolTick(ped)
    local c = nowMs()
    if pool.phase == "wait" then -- let the game settle first
        if c - pool.t0 > 4000 then pool.phase = "load"; pool.t0 = c; pool.asked = 0 end
    elseif pool.phase == "load" then
        if c - pool.asked < 250 then return end
        pool.asked = c
        local left, ready = 0, {}
        for _, it in ipairs(pool.items) do
            if not it.o and it.tries < 3 then
                if call("STREAMING::HAS_MODEL_LOADED", "u64->b", it.hash) then ready[#ready + 1] = it
                else left += 1; call("STREAMING::REQUEST_MODEL", "u64,i32->", it.hash, 0) end
            end
        end
        if left > 0 and c - pool.t0 < 10000 then return end
        if left > 0 then log(string.format("props: %d models did not load", left)) end
        local n = 0
        for i, it in ipairs(ready) do
            if n >= 30 then break end -- VISE follows 32 at a time
            it.x, it.y, it.z = W.px + (i % 6 - 2.5) * 2, W.py + (i // 6 - 2.5) * 2, W.pz - 4 -- out of sight under the ground, 2 m apart
            it.tries += 1; it.made = call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", it.hash, it.x, it.y, it.z, false) == 1
            if it.made then n += 1 end
        end
        pool.phase = "find"; pool.t1 = c; pool.n = n
        log(string.format("props: %d models ready after %.1f s, creating %d objects (this blocks the game once)", #ready, (c - pool.t0) / 1000, n))
    elseif pool.phase == "find" then
        local left = 0
        for _, it in ipairs(pool.items) do
            if it.made and not it.o then
                local o = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,b,b,b->h", it.x, it.y, it.z, 0.9, it.hash, false, false, true)
                if o and call("ENTITY::DOES_ENTITY_EXIST", "h->b", o) then
                    it.o = o; it.made = nil
                    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", o, true, true)
                    park(it)
                else left += 1 end
            end
        end
        if left == 0 or c - pool.t1 > 5000 then
            local have, again = 0, false
            for _, it in ipairs(pool.items) do
                it.made = nil
                if it.o then have += 1 elseif it.tries < 3 then again = true end
            end
            log(string.format("props: %d of %d objects there, %.2f s after creating them", have, #pool.items, (c - pool.t1) / 1000))
            pool.ped = ped; pool.t0 = c; pool.asked = 0; pool.phase = again and "load" or "ready"
        end
    else
        -- the hidden props follow the player under the ground, so they are never left behind in another part of the map
        if pool.ped ~= ped or c - (pool.look or 0) > 3000 then
            if pool.ped ~= ped then log("props: another character") end
            pool.ped = ped; pool.look = c
            local gone = 0
            for _, it in ipairs(pool.items) do
                if it.o and not exists(it) then it.o = nil; it.tries = 0; gone += 1
                elseif it.o and not it.used and not (cal and it == pool.items[1]) then park(it) end
            end
            if gone > 0 then pool.gone = true; log(string.format("props: %d objects went away", gone)) end
        end
        -- made again only when an emote needs one of them
        if pool.gone and next(active) then
            for _, p in ipairs(active) do
                if not p.it or not p.it.o then pool.phase = "load"; pool.t0 = c; pool.asked = 0; pool.gone = nil; active = {}; return end
            end
        end
        if not ordersKnown then -- rotation order test: no turn, then a known turn, both hidden on the ped's origin
            local it = pool.items[1]
            if not exists(it) or it.used then return end
            cal = cal or { n = 0 }; cal.n += 1
            if cal.n == 1 then unpark(it); attach(it.o, ped, -1, 0, 0, 0, 0, 0, 0)
            elseif cal.n == 4 then cal.a = axesOf(ped); cal.b = axesOf(it.o); attach(it.o, ped, -1, 0, 0, 0, 0.5, 0.7, 0.9)
            elseif cal.n == 7 then
                local a, b = axesOf(ped), axesOf(it.o)
                if cal.a and cal.b and a and b then
                    local r = transposeMul(transposeMul(cal.a, cal.b), transposeMul(a, b)); local best, at = 99, nil
                    local v = { 0.5, 0.7, 0.9 }
                    for _, o in ipairs(ORDERS) do
                        local t = mulm(mulm(axisM(o[1], v[o[1]]), axisM(o[2], v[o[2]])), axisM(o[3], v[o[3]])); local e = 0
                        for i = 1, 3 do for j = 1, 3 do e = math.max(e, math.abs(t[i][j] - r[i][j])) end end
                        if e < best then best, at = e, o end
                    end
                    if at and best < 0.1 then order = at end
                    log(string.format("props: rotation order %d%d%d, error %.3f%s", at and at[1] or 0, at and at[2] or 0, at and at[3] or 0, best, best < 0.1 and "" or " (kept 312)"))
                end
                ordersKnown = true; cal = nil; park(it)
            end
        end
    end
end
local function dropProps()
    for _, p in ipairs(active) do
        if p.it then p.it.used = nil; if exists(p.it) then park(p.it) end end
    end
    active = {}
end
local function propTick()
    local ped = playerPed(); if not ped then return end
    poolTick(ped)
    -- which emote should have its props out
    local want = E and E.me and E.m or nil
    if active.m ~= want then
        dropProps(); active.m = want
        for i, d in ipairs(want and PROPS[want.id] or {}) do
            local p = { d = d }
            for _, it in ipairs(pool.items) do if it.h == d.h and not it.used then p.it = it; it.used = true; if exists(it) then unpark(it) end; break end end
            if d.bone == "" then p.bone = -1 -- on the player as a whole (chair)
            elseif d.bone then p.bone = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", ped, vise.joaat(d.bone)) end
            active[i] = p
        end
        if #active > 0 then log(string.format("props: %d for %s (%s)", #active, want.name, pool.phase)) end
    end
    if #active == 0 or not ordersKnown then return end
    for _, p in ipairs(active) do p.o = p.it and p.it.o end
    if not E.started then return end
    -- where the dance is: the clip itself knows best
    local part = E.part; if not part then return end
    local _, ph = partAt(T(), E.moving)
    local dur = E.m.ms[part] or 1000
    local real = call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", ped, E.dict, E.clip[part])
    if real and real > 0 then ph = real; if not P then ph += W.dt * 1000 * E.rate / dur end end -- the hand moves on before this frame is drawn
    if part == "loop" or part == "move" then ph %= 1 else ph = math.clamp(ph, 0, 1) end
    local age, ms = T(), E.m.ms
    for _, p in ipairs(active) do
        local d = p.d
        if p.o then
            local show = age >= (d.show or 0)
            if show and (d.hide or 0) > 0 and age >= d.hide and not (ms.loop and d.hide >= (ms.intro or 0) + ms.loop - 600) then show = false end
            if d.float then -- hangs above the player and turns (disco ball)
                attach(p.o, ped, -1, 0, 0, d.float, 0, 0, wrapPi(math.rad(d.spin) * age / 1000))
            elseif d.t[part] then
                p.data = p.data or {}
                local q = p.data[part]
                if not q then local b, n = unb64(d.t[part]); q = { b, n }; p.data[part] = q end
                local b, n = q[1], q[2]
                if n > 1 or p.on ~= part then
                    p.on = part
                    local f = ph * (n - 1); local k = math.clamp(math.floor(f), 0, math.max(0, n - 2)); local w = n > 1 and f - k or 0
                    local v = {}
                    for j = 0, 6 do
                        local a = buffer.readi16(b, k * 14 + j * 2); local e = n > 1 and buffer.readi16(b, k * 14 + 14 + j * 2) or a
                        v[j] = a + (e - a) * w
                    end
                    p.out = buffer.readi16(b, k * 14 + 4) < -25000 or n > 1 and buffer.readi16(b, k * 14 + 18) < -25000 -- z under -2.5 m = not there at this moment
                    local l = math.sqrt(v[3] ^ 2 + v[4] ^ 2 + v[5] ^ 2 + v[6] ^ 2)
                    local rx, ry, rz = eulerOf(qmat(v[3] / l, v[4] / l, v[5] / l, v[6] / l), order)
                    attach(p.o, ped, p.bone, v[0] / 10000, v[1] / 10000, v[2] / 10000, rx, ry, rz)
                end
            end
            if p.out then show = false end
            if show ~= p.it.vis then p.it.vis = show; call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p.o, show) end
        end
    end
end

local padLogged, padSeen = false, {}
local PAD_NAMES = { "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT", "A", "B", "X", "Y", "LB", "RB", "BACK", "START" }
local function padDiag()
    if not padLogged then
        padLogged = true
        log(string.format("controller: connected %s, type %s, backend %s, name %s", tostring(vise.input.pad_connected()),
            tostring(vise.input.pad_type()), tostring(vise.input.pad_backend()), tostring(vise.input.pad_name())))
    end
    for _, b in ipairs(PAD_NAMES) do
        if vise.input.pad_just_pressed(b) and not padSeen[b] then padSeen[b] = true; log("controller button seen: " .. b) end
    end
end

vise.on_tick(function(dt)
    W.now += dt * 1000; W.dt = math.clamp(dt, 0.001, 0.1)
    if W.now > 3000 then padDiag() end
    local ped = playerPed()
    if ped then
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
        if x then W.px, W.py, W.pz = x, y, z end
    end
    if pauseTick() then return end
    inputTick()
    moveTick()
    animTick()
    crowdTick()
    propTick()
    musicTick()
end)
vise.on_unload(function() endEmote("script unloaded"); deleteProps() end)

-- ---- drawing (render thread: no natives here) ----
-- The overlay only keeps a limited number of pictures, with one file per icon later pages stayed empty. The icons are on a
-- few sheets of SHEET x SHEET icons (slot order); the clip rectangle shows one of them.
local SHEET = 8
local SHEETS = { --SHEETS-- }
local imageBad = {}
local function image(path, x, y, w, h, alpha)
    local ok = vise.ui.draw_image(path, x, y, w, h, 1, 1, 1, alpha)
    if ok == false then
        local n = (imageBad[path] or 0) + 1; imageBad[path] = n
        if n == 120 then log("picture does not show: " .. path) end
    end
end
local function drawIcon(slot, x, y, size, alpha)
    local k = slot % (SHEET * SHEET)
    vise.ui.push_clip_rect(x + 1, y + 1, size - 2, size - 2)
    image("emotewheel/" .. SHEETS[slot // (SHEET * SHEET) + 1], x - k % SHEET * size, y - k // SHEET * size, size * SHEET, size * SHEET, alpha)
    vise.ui.pop_clip_rect()
end
-- Fortnite's font (Burbank Big Condensed Black): every text is a ready picture on a sheet (VISE's font loading dropped letters).
local TEXTSHEETS = { --TEXTSHEETS-- }
local TEXTS = require("emotewheel_texts") -- sheet, x, y, width; 64 px high
local function text(x, y, s, size, alpha) -- centred at x, y
    local c = TEXTS[s]; if not c then return end
    local k = size / 46; local w, h = c[4] * k, 64 * k
    x -= w / 2; y -= h / 2
    vise.ui.push_clip_rect(x, y, w, h)
    image("emotewheel/" .. TEXTSHEETS[c[1]], x - c[2] * k, y - c[3] * k, 2048 * k, 2048 * k, alpha)
    vise.ui.pop_clip_rect()
end
-- a line out of several ready pictures: names of buttons and what they do
local GAP = {}
local function row(x, y, list, size, alpha)
    local k = size / 46; local w = 0
    for _, q in ipairs(list) do w += q == GAP and 22 * k or TEXTS[q] and (TEXTS[q][4] - 14) * k or 0 end
    x -= w / 2
    for _, q in ipairs(list) do
        if q == GAP then x += 22 * k
        elseif TEXTS[q] then local l = (TEXTS[q][4] - 14) * k; text(x + l / 2, y, q, size, alpha); x += l end
    end
end
local function names(list, b, gap) -- "L3 + R3"
    if gap then list[#list + 1] = GAP end
    for i, x in ipairs(b or {}) do if i > 1 then list[#list + 1] = b.kind == "seq" and ">" or "+" end; list[#list + 1] = x[1] end
end
vise.ui.on_hud(function()
    local vw, vh = vise.ui.viewport_size()
    -- the pause menu stops the script ticks, not this callback: stop the music from here
    if W.real and nowMs() - W.real > 400 then pauseEmote("menu") end
    if vw <= 0 then return end
    if prompt and not W.open then row(vw - vh * 0.16, vh * 0.93, { "NOW HOLD", GAP, prompt[2][1] }, vh * 0.03, 1) end
    if not W.open then return end
    local S = vh * 0.65
    local cx, cy = vw * 0.5, vh * 0.5
    image("emotewheel/wheel_bg.png", cx - S / 2, cy - S / 2, S, S, 1)
    if W.sel >= 0 then image("emotewheel/wheel_sel" .. W.sel .. ".png", cx - S / 2, cy - S / 2, S, S, 1) end
    local r, icon = S * 0.36, S * 0.15
    for k = 0, SLOTS - 1 do
        local m = bySlot[W.page * SLOTS + k]
        if m then
            local a = math.rad(k * 45)
            local x, y = cx + math.sin(a) * r, cy - math.cos(a) * r
            local alpha = (k == W.sel) and 1 or 0.6
            drawIcon(m.slot, x - icon / 2, y - icon / 2 - 8, icon, alpha)
            if TRAVERSAL and m.ms and m.ms.move then -- the arrow: you can walk with this one
                local aw = icon * 0.5; image("emotewheel/walk.png", x + icon * 0.2, y - icon / 2 - 8 - aw * 0.12, aw, aw * 288 / 512, k == W.sel and 1 or 0.85)
            end
            text(x, y + icon / 2 + vh * 0.004, m.caps, vh * 0.024, k == W.sel and 1 or 0.85)
        end
    end
    local m = W.sel >= 0 and bySlot[W.page * SLOTS + W.sel] or nil
    local centre = m and m.caps or "CANCEL"
    text(cx, cy, centre, vh * (#centre > 18 and 0.025 or 0.036), 1)
    local b = W.padMode and BIND.pad or BIND.key; local y, k = cy + S / 2 + vh * 0.048, vh * 0.02
    local hint = { W.padMode and "RIGHT STICK: PICK" or "MOUSE / WASD / 1-8: PICK" }
    if pages > 1 and (b.PagePrev or b.PageNext) then names(hint, b.PagePrev, true); if b.PagePrev and b.PageNext then hint[#hint + 1] = "/" end; names(hint, b.PageNext, not b.PagePrev); hint[#hint + 1] = ": PAGE" end
    hint[#hint + 1] = GAP; hint[#hint + 1] = "RELEASE: PLAY"
    if b.NpcOnly then names(hint, b.NpcOnly, true); hint[#hint + 1] = ": NPCS ONLY" end
    row(cx, y, hint, k, 0.85)
    if pages > 1 then
        local pg = {}; names(pg, b.PagePrev); pg[#pg + 1] = GAP; pg[#pg + 1] = string.format("%d / %d", W.page + 1, pages); pg[#pg + 1] = GAP; names(pg, b.PageNext)
        row(cx, cy + S / 2 + vh * 0.02, pg, vh * 0.026, 1)
    end
end)

log(string.format("ready: %d emotes on %d pages", #EMOTES, pages))
