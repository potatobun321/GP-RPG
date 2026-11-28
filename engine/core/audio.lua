-- engine/core/audio.lua
-- Drop-in AudioManager: auto-discovers content/audio/sfx and content/audio/music.

local Audio = {
    sfx    = {}, -- id -> Source (static)
    music  = {}, -- id -> Source (stream)
    volumes = {
        master = 1.0,
        music  = 0.7,
        sfx    = 1.0,
    },
    muted = false,
    currentMusic = nil,
    currentMusicId = nil,
    fade = nil, -- { source, from, to, dur, t, stopOnEnd }
}

local VALID_EXT = { [".ogg"] = true, [".wav"] = true, [".mp3"] = true, [".flac"] = true }

local function effectiveVol(bus)
    if Audio.muted then return 0 end
    local m = Audio.volumes.master or 1.0
    local b = Audio.volumes[bus] or 1.0
    return math.max(0, math.min(1, m * b))
end

local function scanDir(dir, mode, target)
    local info = love.filesystem.getInfo(dir)
    if not info or info.type ~= "directory" then return end

    for _, file in ipairs(love.filesystem.getDirectoryItems(dir)) do
        local ext = file:match("^.+(%..+)$")
        if ext and VALID_EXT[ext:lower()] then
            local id = file:sub(1, #file - #ext)
            local ok, src = pcall(love.audio.newSource, dir .. "/" .. file, mode)
            if ok and src then
                target[id] = src
            else
                print("[Audio] Failed to load: " .. dir .. "/" .. file)
            end
        end
    end
end

function Audio.load()
    Audio.sfx = {}
    Audio.music = {}
    scanDir("content/audio/sfx", "static", Audio.sfx)
    scanDir("content/audio/music", "stream", Audio.music)
end

function Audio.playSFX(id, opts)
    if not id or id == "" then return nil end
    local base = Audio.sfx[id]
    if not base then return nil end

    local vol = effectiveVol("sfx") * ((opts and opts.volume) or 1.0)
    if vol <= 0 then return nil end

    local src = base:clone()
    src:setVolume(vol)
    local pitch = (opts and opts.pitch) or 1.0
    if opts and opts.jitter and opts.jitter > 0 then
        pitch = pitch + (love.math.random() * 2 - 1) * opts.jitter
    end
    src:setPitch(math.max(0.25, pitch))
    src:play()
    return src
end

function Audio.playMusic(id, opts)
    if not id or id == "" then return false end
    local src = Audio.music[id]
    if not src then return false end

    if Audio.currentMusicId == id and Audio.currentMusic and Audio.currentMusic:isPlaying() then
        return true
    end

    if Audio.currentMusic then
        Audio.currentMusic:stop()
    end

    local looping = (not opts) or (opts.loop ~= false)
    src:setLooping(looping)
    local targetVol = effectiveVol("music")
    local fadeIn = (opts and opts.fadeIn) or 0
    if fadeIn > 0 then
        src:setVolume(0)
        Audio.fade = { source = src, from = 0, to = targetVol, dur = fadeIn, t = 0, stopOnEnd = false }
    else
        src:setVolume(targetVol)
        Audio.fade = nil
    end
    src:play()
    Audio.currentMusic = src
    Audio.currentMusicId = id
    return true
end

function Audio.stopMusic(fadeOut)
    if not Audio.currentMusic then return end
    if fadeOut and fadeOut > 0 then
        Audio.fade = {
            source = Audio.currentMusic,
            from = Audio.currentMusic:getVolume(),
            to = 0,
            dur = fadeOut,
            t = 0,
            stopOnEnd = true,
        }
    else
        Audio.currentMusic:stop()
        Audio.currentMusic = nil
        Audio.currentMusicId = nil
        Audio.fade = nil
    end
end

function Audio.setVolume(bus, val)
    val = math.max(0, math.min(1, tonumber(val) or 1))
    if bus == "master" or bus == "music" or bus == "sfx" then
        Audio.volumes[bus] = val
    end
    if Audio.currentMusic and not Audio.fade then
        Audio.currentMusic:setVolume(effectiveVol("music"))
    end
end

function Audio.getVolume(bus)
    return Audio.volumes[bus] or 1.0
end

function Audio.toggleMute()
    Audio.muted = not Audio.muted
    if Audio.currentMusic and not Audio.fade then
        Audio.currentMusic:setVolume(effectiveVol("music"))
    end
    return Audio.muted
end

function Audio.update(dt)
    if not Audio.fade then return end
    local f = Audio.fade
    f.t = math.min(f.dur, f.t + dt)
    local u = f.t / f.dur
    f.source:setVolume(f.from + (f.to - f.from) * u)
    if f.t >= f.dur then
        if f.stopOnEnd then
            f.source:stop()
            if Audio.currentMusic == f.source then
                Audio.currentMusic = nil
                Audio.currentMusicId = nil
            end
        end
        Audio.fade = nil
    end
end

function Audio.list()
    local sfxList, musicList = {}, {}
    for k in pairs(Audio.sfx)   do table.insert(sfxList, k) end
    for k in pairs(Audio.music) do table.insert(musicList, k) end
    table.sort(sfxList)
    table.sort(musicList)
    return sfxList, musicList
end

return Audio
