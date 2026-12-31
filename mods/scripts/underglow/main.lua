-- Custom Underglow: strips of coloured light on the road under your car. Separate from the mod shop's underglow.
-- Every car keeps its own look, known by its model and number plate.
-- ViceMenu (F4) > Lua mods > Custom Underglow. Keys: F14 on/off, F15 next colour.

local COLOURS = {
  {"Red", 255, 0, 0},        {"Crimson", 220, 0, 50},    {"Orange", 255, 100, 0},  {"Amber", 255, 170, 0},
  {"Gold", 255, 200, 40},    {"Yellow", 255, 255, 0},    {"Lime", 150, 255, 0},    {"Green", 0, 255, 0},
  {"Mint", 60, 255, 170},    {"Teal", 0, 200, 180},      {"Cyan", 0, 255, 255},    {"Ice Blue", 140, 210, 255},
  {"Blue", 0, 60, 255},      {"Midnight", 40, 0, 180},   {"Violet", 130, 0, 255},  {"Purple", 180, 0, 220},
  {"Magenta", 255, 0, 255},  {"Hot Pink", 255, 20, 147}, {"Rose", 255, 110, 150},  {"White", 255, 255, 255},
  {"Warm White", 255, 190, 120},
}
-- New effects go at the end: a car's saved effect is its number here.
local EFFECTS = {"Steady", "Pulse", "Rainbow", "Police", "Comet", "Twin Comets", "Rainbow Wave", "Scanner", "Ripple",
  "Fill Up", "Heartbeat", "Strobe", "Twinkle", "Fire",
  "Chase", "Rainbow Comet", "Two Tone", "Lightning", "Ocean", "Lava", "Aurora", "Sunset", "Candy Cane", "Side to Side",
  "Crossfire", "Burst", "Glitch", "Spin Up", "Disco"}
local BRIGHT = {{"Low", 4}, {"Medium", 9}, {"High", 18}, {"Max", 36}}
local SIZES = {{"Small", 0.4}, {"Medium", 0.55}, {"Large", 0.75}}  -- reach in metres; more gets into the cabin

local names, steps = {}, {}
for i, c in ipairs(COLOURS) do names[i] = c[1] end
names[#names + 1] = "Custom"
for v = 0, 255, 15 do steps[#steps + 1] = tostring(v) end

-- A look's numbers: the default and the highest each can be.
local FIELDS = {colour = {18, #names}, effect = {1, #EFFECTS}, bright = {2, #BRIGHT}, size = {2, #SIZES},
  red = {18, #steps}, green = {1, #steps}, blue = {18, #steps}}

local function newLook(from)
  from = type(from) == "table" and from or {}
  local l = {on = from.on == true}
  for k, f in pairs(FIELDS) do
    local v = math.tointeger(from[k])
    l[k] = v and v >= 1 and v <= f[2] and v or f[1]
  end
  return l
end

local cars = vh.store.get("cars", {})
if type(cars) ~= "table" then cars = {} end
local car, key, look  -- the car you are in or last got out of, its name in the store, its look

-- nil while the plate is not known: the look then lasts until you get in another car.
local function carKey(v)
  local plate = vh.vehicle_plate(v)
  if type(plate) ~= "string" or not plate:find("%w") then return nil end
  return string.format("%X %s", vh.model_key(v), plate)
end

local function save()
  if not key then return end
  cars[key] = look
  vh.store.set("cars", cars)
end

local page = vh.page("Custom Underglow")

local function choose(label, options, field)
  page:choice(label, options, look[field], function(i)
    look[field] = i
    save()
  end)
end

local function setOn(value)
  look.on = value
  save()
  vh.notify(value and ("Underglow on: " .. names[look.colour]) or "Underglow off")
end

local function build()
  page:clear()
  if not look then
    page:info("Get in a car first. Each car keeps its own underglow.")
    return
  end
  page:toggle("Underglow", look.on, setOn)
  choose("Colour", names, "colour")
  choose("Effect", EFFECTS, "effect")
  choose("Brightness", {"Low", "Medium", "High", "Max"}, "bright")
  choose("Spread", {"Small", "Medium", "Large"}, "size")
  page:info("For Colour: Custom")
  choose("Red", steps, "red")
  choose("Green", steps, "green")
  choose("Blue", steps, "blue")
end
build()

vh.hotkey("F14", function()
  if not look then vh.notify("Get in a car first") return end
  setOn(not look.on)
  build()
end)
vh.hotkey("F15", function()
  if not look then vh.notify("Get in a car first") return end
  look.colour = look.colour % #names + 1
  save()
  vh.notify("Underglow colour: " .. names[look.colour])
  build()
end)

local function hue(h)  -- 0..1 to r, g, b
  local function part(n)
    local k = (n + h * 6) % 6
    return math.floor(255 * (1 - math.max(0, math.min(k, 4 - k, 1))))
  end
  return part(5), part(3), part(1)
end

local function rgb(t)
  if EFFECTS[look.effect] == "Rainbow" then return hue((t / 6) % 1) end
  if EFFECTS[look.effect] == "Police" then
    if (t * 3) % 1 < 0.5 then return 255, 0, 0 end
    return 0, 40, 255
  end
  local c = COLOURS[look.colour]
  if c then return c[2], c[3], c[4] end
  return (look.red - 1) * 15, (look.green - 1) * 15, (look.blue - 1) * 15
end

-- Effects that differ from light to light. Each gets the time, the light's place round the car (0 to 1), how far
-- forward it is (0 back, 1 front), its number, how far right it is (-1 to 1) and the look's colour, and gives how
-- bright it is (0 to 1) and, when not the look's colour, r, g, b.
local function comet(d) return math.max(0.06, 1 - d * 3.5) end  -- d: how far behind the head, in rounds

local function noise(n) return math.sin(n * 12.9898) * 43758.5453 % 1 end  -- the same n always gives the same 0 to 1

local function blend(a, b, m)
  local function part(i) return math.floor(a[i] + (b[i] - a[i]) * m) end
  return part(1), part(2), part(3)
end

local function through(list, h)  -- fades from each colour to the next as h goes 0 to 1, and back to the first
  local at = h % 1 * #list
  local i = math.floor(at) % #list
  return blend(list[i + 1], list[(i + 1) % #list + 1], at % 1)
end

local OCEAN = {{0, 40, 255}, {0, 150, 255}, {0, 255, 200}, {0, 110, 255}}
local LAVA = {{255, 15, 0}, {255, 60, 0}, {255, 130, 0}, {200, 0, 0}}
local AURORA = {{0, 255, 90}, {0, 220, 200}, {120, 0, 255}, {0, 200, 255}}
local SUNSET = {{255, 120, 0}, {255, 40, 80}, {200, 0, 200}, {90, 0, 255}, {255, 20, 120}}

local MOVING = {
  ["Comet"] = function(t, p) return comet((t * 0.6 - p) % 1) end,
  ["Twin Comets"] = function(t, p) return comet(((t * 0.4 - p) % 0.5) * 2) end,
  ["Rainbow Wave"] = function(t, p) return 1, hue((p - t * 0.35) % 1) end,
  ["Scanner"] = function(t, p, f)
    return math.max(0.05, 1 - math.abs(f - (0.5 - 0.5 * math.cos(t * 2.6))) * 4)
  end,
  ["Ripple"] = function(t, p, f) return 0.1 + 0.9 * (0.5 + 0.5 * math.sin((f * 2 + t * 0.9) * 2 * math.pi)) ^ 2 end,
  ["Fill Up"] = function(t, p, f)
    local c = t * 0.5 % 2  -- fills from the back in the first half, empties in the second
    return ((c < 1 and f <= c * 1.15) or (c >= 1 and f > (c - 1) * 1.15)) and 1 or 0.04
  end,
  ["Heartbeat"] = function(t)
    local c = t % 1.2
    return 0.12 + 0.88 * math.max(math.exp(-((c - 0.15) / 0.07) ^ 2), 0.7 * math.exp(-((c - 0.42) / 0.09) ^ 2))
  end,
  ["Strobe"] = function(t) return t * 2.5 % 1 < 0.3 and 1 or 0 end,
  ["Twinkle"] = function(t, p, f, i)
    return 0.1 + 0.9 * (0.5 + 0.5 * math.sin(t * (1.8 + i * 7 % 5 * 0.45) + i * 2.4)) ^ 6
  end,
  ["Fire"] = function(t, p, f, i)
    local h = 0.5 + 0.25 * math.sin(t * 9 + i * 1.7) + 0.25 * math.sin(t * 14.3 + i * 4.1)
    return 0.35 + 0.65 * h, 255, math.floor(30 + 100 * h), 0
  end,
  ["Chase"] = function(t, p, f, i) return (i - math.floor(t * 9)) % 4 < 2 and 1 or 0.04 end,
  ["Rainbow Comet"] = function(t, p) return comet((t * 0.6 - p) % 1), hue((t * 0.15 + p) % 1) end,
  ["Two Tone"] = function(t, p, f, i, x, r, g, b)  -- the look's colour and its partner, turning round the car
    if (p + t * 0.3) % 1 < 0.5 then return 1 end
    if math.max(r, g, b) - math.min(r, g, b) < 40 then return 1, 0, 60, 255 end  -- white has no partner: blue
    return 1, b, r, g
  end,
  ["Lightning"] = function(t)  -- a double flash at an odd moment in most 1.3 s spells
    local spell = math.floor(t / 1.3)
    local since = t % 1.3 - noise(spell) * 0.7
    if since < 0 or noise(spell + 0.5) < 0.25 then return 0.06 end
    local flash = math.max(math.exp(-since * 14), since > 0.16 and math.exp(-(since - 0.16) * 7) or 0)
    if flash < 0.08 then return 0.06 end
    return flash, 200, 220, 255
  end,
  ["Ocean"] = function(t, p, f)
    return 0.55 + 0.45 * math.sin((f * 1.5 - t * 0.4) * 2 * math.pi), through(OCEAN, p + t * 0.08)
  end,
  ["Lava"] = function(t, p, f, i)
    return 0.7 + 0.3 * math.sin(t * 1.3 + i * 0.9), through(LAVA, p * 2 + t * 0.06 + 0.1 * math.sin(t * 0.7 + i * 0.5))
  end,
  ["Aurora"] = function(t, p)
    return 0.6 + 0.4 * math.sin(t * 0.8 + p * 4 * math.pi), through(AURORA, p + 0.3 * math.sin(t * 0.35) + t * 0.05)
  end,
  ["Sunset"] = function(t, p, f) return 1, through(SUNSET, f * 0.4 + t * 0.07) end,
  ["Candy Cane"] = function(t, p)
    if (p * 6 - t * 0.8) % 1 < 0.5 then return 1, 255, 0, 0 end
    return 0.8, 255, 255, 255
  end,
  ["Side to Side"] = function(t, p, f, i, x) return math.max(0.05, math.min(1, 0.5 + 0.75 * x * math.sin(t * 4))) end,
  ["Crossfire"] = function(t, p)  -- two comets that pass each other, one in the look's colour and one white
    local one, two = comet((t * 0.5 - p) % 1), comet((t * 0.5 + p) % 1)
    if two > one then return two, 255, 255, 255 end
    return one
  end,
  ["Burst"] = function(t, p, f)  -- shoots from the middle of the car to both ends
    local behind = t % 1 * 1.6 - math.abs(f - 0.5) * 2
    return behind >= 0 and math.max(0.05, 1 - behind * 1.6) or 0.05
  end,
  ["Glitch"] = function(t, p, f, i)
    local n = noise(math.floor(t * 12) + math.floor(i / 4) * 31)
    if n > 0.9 then return 1, 255, 255, 255 end
    return n < 0.3 and 0 or n < 0.45 and 0.3 or 1
  end,
  ["Spin Up"] = function(t, p)  -- 9 whole rounds in 6 s, each faster than the last
    return comet(((t % 6) ^ 2 * 0.25 - p) % 1)
  end,
  ["Disco"] = function(t, p, f, i) return 1, hue(noise(math.floor(t * 2.5) * 7 + math.floor(i / 3) * 13)) end,
}

local LIFT = 0.12  -- the lights' height above the road
local GAP = 0.2    -- between two lights: close enough to look like one line
local MOST = 60    -- lights on one car

-- A wheel's place, seen from the car: right, forward. nil when it has no such wheel.
local function wheel(v, name)
  local good, at = pcall(function()
    local hash = vh.joaat(name)
    if hash >= 0x80000000 then hash = hash - 0x100000000 end
    local i = vh.native("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", v, hash)
    if not i or i <= 0 then return nil end
    return vh.native("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", v,
      vh.native("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", v, i))
  end)
  if good and at and math.abs(at.x) < 2 and math.abs(at.y) < 8 then return at end
end

-- The strips' lights for this car: one line along each side between the wheels, one under each bumper.
-- They go once round the car: left side to the back, across, right side to the front, across.
local function strips(v)
  local lf, rf, lr = wheel(v, "wheel_lf"), wheel(v, "wheel_rf"), wheel(v, "wheel_lr")
  local half, front, rear, how = 0.8, 1.4, -1.4, "default size"
  if lf and lr and lf.y - lr.y > 0.8 then
    half, front, rear, how = math.max(0.2, math.abs(lf.x), rf and math.abs(rf.x) or 0), lf.y, lr.y, "from its wheels"
  end
  local nose, tail = front + 0.55, rear - 0.25
  local lines = {
    {-half, front - 0.4, -half, rear + 0.4}, {0.2 - half, tail, half - 0.2, tail},
    {half, rear + 0.4, half, front - 0.4}, {half - 0.2, nose, 0.2 - half, nose},
  }
  local total = 0
  for _, l in ipairs(lines) do
    l.long = math.sqrt((l[3] - l[1]) ^ 2 + (l[4] - l[2]) ^ 2)
    total = total + l.long
  end
  local gap = math.max(GAP, total / (MOST - #lines))
  local spots = {}
  for _, l in ipairs(lines) do
    local n = math.floor(l.long / gap)
    for i = 0, n do
      local p = n > 0 and i / n or 0.5
      spots[#spots + 1] = {l[1] + (l[3] - l[1]) * p, l[2] + (l[4] - l[2]) * p}
    end
  end
  for i, s in ipairs(spots) do
    s.round, s.ahead, s.side = (i - 1) / #spots, (s[2] - tail) / (nose - tail), s[1] / half
  end
  vh.log(string.format("strips %s: half width %.2f, axles %.2f and %.2f, %d lights", how, half, front, rear, #spots))
  return spots
end

local spots, nextLook
local function useCar(v)
  car, key, spots = v, carKey(v), nil
  look = newLook(key and cars[key])
  nextLook = vh.ticks() + 1000
  build()
end

vh.on_frame(function()
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  if not me then return end
  -- The car you are in, or the one you last got out of.
  local now = vh.native("PED::GET_VEHICLE_PED_IS_USING", me, false)
  if now and now ~= car then useCar(now) end
  if not car then return end
  if not vh.native("ENTITY::DOES_ENTITY_EXIST", car) then
    car, key, look = nil, nil, nil
    build()
    return
  end
  if not key and vh.ticks() >= nextLook then  -- a new car gets its plate a moment later
    nextLook = vh.ticks() + 1000
    key = carKey(car)
    if key and cars[key] then
      look = newLook(cars[key])
      build()
    elseif key and look.on then
      save()
    end
  end
  if not look.on then return end
  spots = spots or strips(car)

  local height = vh.native("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", car, true)
  -- just above the road; in the air the lights stay with the car
  local z = (height > 0 and height < 1.5) and (LIFT - height) or -0.4

  local t = vh.ticks() / 1000
  local r, g, b = rgb(t)
  local power, reach = BRIGHT[look.bright][2], SIZES[look.size][2]
  if EFFECTS[look.effect] == "Pulse" then power = power * (0.6 + 0.4 * math.sin(t * 3)) end
  -- The car's own directions, so that each light needs no call of its own to find its place.
  local function at(x, y) return vh.native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", car, {x = x, y = y, z = z}) end
  local o, x1, y1 = at(0, 0), at(1, 0), at(0, 1)
  local moving = MOVING[EFFECTS[look.effect]]
  for i, s in ipairs(spots) do
    local level, r2, g2, b2 = 1, nil, nil, nil
    if moving then level, r2, g2, b2 = moving(t, s.round, s.ahead, i, s.side, r, g, b) end
    if level > 0 then vh.native("GRAPHICS::DRAW_LIGHT_WITH_RANGE", {
      x = o.x + (x1.x - o.x) * s[1] + (y1.x - o.x) * s[2],
      y = o.y + (x1.y - o.y) * s[1] + (y1.y - o.y) * s[2],
      z = o.z + (x1.z - o.z) * s[1] + (y1.z - o.z) * s[2],
    }, r2 or r, g2 or g, b2 or b, reach, power * level) end
  end
end)
