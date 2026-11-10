-- Turning points on a TTS custom token's image into table positions.
-- Measured on the Flamme Rouge Workshop table (see tts/flamme-rouge/profile.lua): a custom token's size follows its
-- image area, so world units per image pixel = TOKEN_C * scale / sqrt(width * height). At rotation 0 the image's
-- right edge points to -x and its bottom edge to +z, so it reads upright for a player sitting at +z.
-- Rotations follow Unity: a positive Y rotation turns +z towards +x. A token with rotZ 180 shows its underside,
-- which mirrors the image across its local z axis.
Workshop = Workshop or {}
local G = {}
Workshop.geometry = G
G.TOKEN_C = 3.732

local function rad(d) return d*math.pi/180 end
local atan2 = math.atan2 or math.atan

function G.unitsPerPixel(shape, scale) return G.TOKEN_C*scale/math.sqrt(shape.w*shape.h) end
local function flipped(t) local z = (t.rot.z or 0)%360; return z>90 and z<270 end
local function rotate(t, lx, lz)
  local a = rad(t.rot.y or 0)
  return lx*math.cos(a)+lz*math.sin(a), -lx*math.sin(a)+lz*math.cos(a)
end

-- t = {pos={x,y,z}, rot={x,y,z}, scale}. Returns world x, z for image pixel (u, v).
function G.toWorld(t, shape, u, v)
  local k = G.unitsPerPixel(shape, t.scale)
  local lx, lz = -(u-shape.w/2)*k, (v-shape.h/2)*k
  if flipped(t) then lx = -lx end
  local dx, dz = rotate(t, lx, lz)
  return t.pos.x+dx, t.pos.z+dz
end

-- A direction on the image (du right, dv down) as a unit direction on the table.
function G.headingToWorld(t, du, dv)
  local lx, lz = -du, dv
  if flipped(t) then lx = -lx end
  local x, z = rotate(t, lx, lz)
  local len = math.sqrt(x*x+z*z)
  return x/len, z/len
end

-- Seen from above, +x is to the right and +z is up, so the right-hand side of a heading is (hz, -hx).
function G.rightOf(hx, hz) return hz, -hx end
-- The Y rotation that points an object's +z along a heading.
function G.headingAngle(hx, hz) return (atan2(hx, hz)*180/math.pi)%360 end
function G.distance(a, b) local dx, dz = a.x-b.x, a.z-b.z; return math.sqrt(dx*dx+dz*dz) end
