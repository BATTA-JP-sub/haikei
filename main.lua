-- name: Map Area Video Player
local playing, frames, fps = false, {}, 20
local sx, sy, sz, startTime = 0, 70, 0, 0
for i = 1, 60 do frames[i] = textures.load("frames/frame_" .. i .. ".png") end
commands.register("playmap", function(args)
  sx, sy, sz = tonumber(args[1]) or 0, tonumber(args[2]) or 70, tonumber(args[3]) or 0
  startTime, playing = os.clock(), true
end)
