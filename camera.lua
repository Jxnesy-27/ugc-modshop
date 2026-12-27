-- The mod shop's camera (N204): it circles the car being modded, turned by
-- dragging on the page and brought closer with the wheel, or sits in the
-- driver's seat to look at the interior. The game's headings are radians,
-- with ahead at (-sin h, cos h); the camera is pointed at a spot, so it
-- needs no rotation of its own.
--
-- Everything here is optional: if the game refuses a camera native, the
-- shop works on without it.

local CAMERA = Hash.joaat("DEFAULT_SCRIPTED_CAMERA")

ShopCam = {}

local cam                  -- the scripted camera, while the shop shows it
local car
local view = "outside"     -- or "inside"
local yaw, pitch, distance -- where the player wants it (degrees, metres)
local forward, side, height
local now                  -- where it is, easing towards that: { yaw, pitch, distance }

local function settings()
    return CONFIG.camera
end

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

-- Where to start each view.
local function reset()
    local c = settings()
    if view == "outside" then
        yaw, pitch, distance = c.yaw, c.pitch, c.distance
    else
        yaw, pitch, distance = 0.0, c.seat.pitch, 0.0
    end
    forward, side, height = 0, 0, c.height
    now = { yaw = yaw, pitch = pitch, distance = distance, forward = forward, side = side, height = height }
end

local function ease(dt)
    local k = math.min(1.0, dt * settings().ease)
    now.yaw = now.yaw + (yaw - now.yaw) * k
    now.pitch = now.pitch + (pitch - now.pitch) * k
    now.distance = now.distance + (distance - now.distance) * k
    now.forward = now.forward + (forward - now.forward) * k
    now.side = now.side + (side - now.side) * k
    now.height = now.height + (height - now.height) * k
end

-- The way `degrees` from the car's ahead, tipped `up` degrees: a unit vector.
local function towards(heading, degrees, up)
    local h, p = heading + math.rad(degrees), math.rad(up)
    return { x = -math.sin(h) * math.cos(p), y = math.cos(h) * math.cos(p), z = math.sin(p) }
end

local function aim()
    local c = settings()
    local heading = ENTITY.GetEntityHeading(car)
    local from, at
    if view == "outside" then
        local centre = ENTITY.GetEntityCoords(car, true)
        local ahead = towards(heading, 0, 0)
        local left = towards(heading, 90, 0)
        centre.x = centre.x + ahead.x * now.forward + left.x * now.side
        centre.y = centre.y + ahead.y * now.forward + left.y * now.side
        centre.z = centre.z + now.height
        local d = towards(heading, now.yaw, now.pitch)
        from = { x = centre.x + d.x * now.distance, y = centre.y + d.y * now.distance, z = centre.z + d.z * now.distance }
        at = centre
    else
        -- The driver's eyes: from where the player sits, turned with the car.
        local seat = ENTITY.GetEntityCoords(PLAYER.PlayerPedId(), true)
        local ahead = towards(heading, 0.0, 0.0)
        from = { x = seat.x + ahead.x * c.seat.forward, y = seat.y + ahead.y * c.seat.forward, z = seat.z + c.seat.up }
        local d = towards(heading, now.yaw, now.pitch)
        at = { x = from.x + d.x * 5.0, y = from.y + d.y * 5.0, z = from.z + d.z * 5.0 }
    end
    CAM.SetCamCoord(cam, from, false)
    CAM.PointCamAtCoord(cam, at)
end

local function lens()
    pcall(CAM.SetCamFov, cam, view == "outside" and settings().fov or settings().seat.fov)
    pcall(CAM.SetCamNearClip, cam, view == "outside" and 0.1 or 0.05)
end

-- Ends the camera; the game's own takes over again.
function ShopCam.stop()
    local was = cam
    cam, car = nil, nil
    if was then
        pcall(CAM.RenderScriptCams, false, false, 0, false, false, 0)
        pcall(CAM.SetCamActive, was, false)
        pcall(CAM.DestroyCam, was, false)
    end
end

-- Shows `vehicle` from the outside, at the usual angle.
function ShopCam.start(vehicle)
    ShopCam.stop()
    view = "outside"
    reset()
    local ok, err = pcall(function()
        cam = CAM.CreateCamera(CAMERA, true)
        car = vehicle
        lens()
        aim()
        CAM.SetCamActive(cam, true)
        CAM.RenderScriptCams(true, false, 0, false, false, 0)
    end)
    if not ok then
        Log.warn("the mod shop camera: " .. tostring(err))
        ShopCam.stop()
        return
    end
    local mine = cam
    Thread.spawn(function()
        local last = Timer.now()
        while cam == mine do
            local t = Timer.now()
            ease(math.min((t - last) / 1000, 0.1))
            last = t
            local fine, why = pcall(aim)
            if not fine then
                Log.warn("the mod shop camera: " .. tostring(why))
                ShopCam.stop()
                break
            end
            Thread.sleep(0)
        end
    end)
end

-- The player dragged `dx`, `dy` pixels on the page.
function ShopCam.turn(dx, dy)
    if not cam then return end
    local c = settings()
    yaw = yaw - dx * c.drag
    if view == "outside" then
        pitch = clamp(pitch + dy * c.drag, c.lowest, c.highest)
    else
        yaw = clamp(yaw, -c.seat.turn, c.seat.turn)
        pitch = clamp(pitch - dy * c.drag, c.seat.lowest, c.seat.highest)
    end
end

-- The wheel turned: `by` > 0 is towards the player, so further away.
function ShopCam.zoom(by)
    if not cam or view ~= "outside" then return end
    local c = settings()
    distance = clamp(distance + by * c.step, c.nearest, c.furthest)
end

-- Outside to the driver's seat and back. Returns the view now.
function ShopCam.switch()
    if not cam then return view end
    view = view == "outside" and "inside" or "outside"
    reset()
    lens()
    return view
end

-- Frame the selected component; dragging and zooming still work afterwards.
function ShopCam.focus(cat)
    if not cam then return end
    local c = settings()
    local inside = cat ~= nil and (cat:sub(1, 3) == "uph" or cat == "inttrim") or cat == "seats" or cat == "steering" or cat == "respray_int_stitching"
    local newView = inside and "inside" or "outside"
    if view ~= newView then
        view = newView
        reset()
        lens()
    end
    if inside then return end
    yaw, pitch, distance = c.yaw, c.pitch, c.distance
    forward, side, height = 0, 0, c.height
    if cat == "rims" or cat == "tyres" or cat == "rimsize" or cat == "brakes" or cat == "respray_brake_caliper"
        or cat == "sidewall" or cat == "rimcolour" or cat == "rimfinish" or cat == "rimlayout" or cat == "rimoem" then
        yaw, pitch, distance = 75, 3, 3.2
        forward, side, height = 1.15, 0.65, -0.35
    elseif cat == "plates" or cat == "platemount" then
        yaw, pitch, distance = 180, 5, 3.0
        forward, height = -2.0, 0.0
    elseif cat == "bumper_r" or cat == "towing" or cat == "exhaust" or cat == "truckbed" or cat == "spoiler"
        or cat == "respray_ext_bumper_r" or cat == "diffuser" or cat == "respray_ext_bedliner" or cat == "respray_eng_exh_tips"
        or cat == "decal_r" or cat == "neon_r" or cat == "lights_bed" or cat == "respray_ext_spoiler_body" then
        yaw, pitch, distance = 145, 13, 4.8
        forward = -1.0
    elseif cat == "bumper_f" or cat == "bullbar" or cat == "bonnet" or cat == "catches"
        or cat == "respray_ext_bonnet" or cat == "scoop" or cat == "respray_ext_bumper_f" or cat == "splitter"
        or cat == "decal_f" or cat == "canards" or cat == "neon_f" or cat == "lights_front" then
        yaw, pitch, distance = 25, 14, 4.5
        forward = 1.0
    elseif cat == "roof" or cat == "lights" or cat == "respray_ext_roof" or cat == "roofcolour" or cat == "lights_roof" then
        yaw, pitch, distance = 55, 30, 4.8
        height = 1.0
    end
end

-- "outside" or "inside"; nil without a camera.
function ShopCam.view()
    return cam and view or nil
end
