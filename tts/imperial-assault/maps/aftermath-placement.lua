-- Aftermath, the Core Set's first mission: where the mod's own 3D model puts each piece, and how that maps onto the
-- Campaign Guide grid in maps/aftermath.lua. Status: it fits OFFLINE (read from the cached save), to be confirmed live.
-- Read on 17 November 2026 from the object named Aftermath inside the Core 3D maps bag (60e8b6), 37 attached children.
-- Not the model with the same GUID (3f7997) in the Lothal 3D maps bag (22789e): that one is Siege on Geonosis, and the
-- first version of this file described it by mistake. Find the right one by bag and name, never by GUID alone.
-- The model is built from tile models plus attached markers. Positions are in squares on the model's own grid: one
-- square is 30/7 of its local units, and x and z are as the model has them (not yet turned to the table). col and row
-- are the same point on the guide's grid (column 1 is the west edge, row 1 the north edge; a square's centre is at a
-- whole number, so 6.5 is the edge between columns 6 and 7), and table is the point on the TTS table once LoadMap has
-- placed the model. The mapping, measured by matching every marker to a point of the same kind in maps/aftermath.lua:
--   col = 6.5 - z, row = 3.5 - x            (model squares to guide squares)
--   table x = 6 * col - 40.5, z = 26.5 - 6 * row   (guide squares to table units)
-- All eight markers (four terminals, three crates and the entrance) land within 0.4 of the centre of a square of the
-- same kind in the guide's grid; the door sits 0.2 from the edge between columns 6 and 7, at the edge between rows 6
-- and 7, as the guide's two square wide door does. The model is placed with LoadMap's numbers in load below. The mod
-- detaches its crates, terminals and door about 500 frames (eight seconds) after it lands and describes them "Current
-- Map", so only then can they be read; the entrance token stays attached.
-- In Buddy's table layout terms (agent/table.lua) Aftermath is: origin x -1.5, z -0.5 (the grid's centre), square 6.0,
-- rotation 0, with Buddy's own lines and markers switched off.
-- Not yet checked in Tabletop Simulator: the turn convention (a turn of 270 sends the model's +z to the table's -x) is
-- Unity's, assumed here. One live reading of the four terminals settles it (docs/notes/imperial-assault-mod-features.md).
-- flipped means the tile is turned face down (its other side up). scenery is the unnamed models (walls and fixtures),
-- lights the three light effects; neither is needed to play. The Portal pieces play the door sound when loaded and sit
-- on the seams at col 4.5 and 8.5, row 3.5; the guide has no point there.
IAMapPlacement = IAMapPlacement or {}
IAMapPlacement.aftermath = {
  mission = 'Aftermath', model = '3f7997', bag = '60e8b6', squareUnits = 30/7,
  trust = 'drafted', how = 'the Aftermath model in the Core 3D bag of the cached save, children read and matched to maps/aftermath.lua', sure = 'high',
  status = 'fits offline (D3 in docs/notes/imperial-assault-mod-features.md), to be confirmed live',
  load = {x=-1.50, y=1.37, z=5.50, rotation=270, scale=1.4},          -- where the mod's LoadMap puts the model
  guide = {col0=6.5, row0=3.5},                                       -- col = col0 - z, row = row0 - x
  layout = {x=-1.5, z=-0.5, square=6.0, rotation=0, cols=12, rows=8}, -- the grid's centre on the table, a square in table units
  tiles = {
    {name='Core 7', x=-1.95, z=4.03, col=2.47, row=5.45, rotation=0, flipped=false},
    {name='Core 10', x=1.04, z=4.03, col=2.47, row=2.46, rotation=180, flipped=false},
    {name='Core 18', x=2.05, z=2.03, col=4.47, row=1.45, rotation=90, flipped=false},
    {name='Core 22', x=0.04, z=0.02, col=6.48, row=3.46, rotation=270, flipped=false},
    {name='Core 25', x=-2.96, z=-2.98, col=9.48, row=6.46, rotation=270, flipped=true},
    {name='Core 32', x=0.04, z=-2.98, col=9.48, row=3.46, rotation=0, flipped=false},
    {name='Core 35', x=-2.96, z=0.03, col=6.47, row=6.46, rotation=270, flipped=false},
    {name='Core 38', x=-2.96, z=1.03, col=5.47, row=6.46, rotation=270, flipped=true},
  },
  markers = {
    {kind='entrance', name='Rebel Entrance', guid='95b7aa', x=2.53, z=3.52, col=2.98, row=0.97, at='3,1', table={x=-22.6, z=20.7}, rotation=90},
    {kind='crate', name='Crate', guid='cdeedf', x=-4.30, z=-4.31, col=10.81, row=7.80, at='11,8', table={x=24.4, z=-20.3}, rotation=270},
    {kind='crate', name='Crate', guid='a5ab25', x=-3.47, z=2.52, col=3.98, row=6.97, at='4,7', table={x=-16.6, z=-15.3}, rotation=270},
    {kind='crate', name='Crate', guid='d6f1f2', x=1.53, z=1.52, col=4.98, row=1.97, at='5,2', table={x=-10.6, z=14.7}, rotation=270},
    {kind='terminal', name='Terminal', guid='32cb4e', x=-4.13, z=-3.48, col=9.98, row=7.63, at='10,8', table={x=19.4, z=-19.3}, rotation=270},
    {kind='terminal', name='Terminal', guid='c381c2', x=-3.30, z=3.55, col=2.95, row=6.80, at='3,7', table={x=-22.8, z=-14.3}, rotation=270},
    {kind='terminal', name='Terminal', guid='ac6ca6', x=-0.47, z=0.52, col=5.98, row=3.97, at='6,4', table={x=-4.6, z=2.7}, rotation=270},
    {kind='terminal', name='Terminal', guid='ceeafd', x=1.53, z=-0.48, col=6.98, row=1.97, at='7,2', table={x=1.4, z=14.7}, rotation=270},
    {kind='door', name='Door', guid='d0e3e4', x=-2.97, z=0.21, col=6.29, row=6.47, table={x=-2.8, z=-12.3}, rotation=90},
    {kind='portal', name='Portal', guid='b519d1', x=0.03, z=2.01, col=4.49, row=3.47, table={x=-13.6, z=5.7}, rotation=270},
    {kind='portal', name='Portal', guid='bb805a', x=0.03, z=-1.99, col=8.49, row=3.47, table={x=10.4, z=5.7}, rotation=270},
  },
  scenery = {
    {x=0.95, z=-2.95, col=9.45, row=2.55, rotation=0, scale={2.14, 0.57}},
    {x=0.04, z=-4.00, col=10.50, row=3.46, rotation=270, scale={2.14, 0.57}},
    {x=0.04, z=2.46, col=4.04, row=3.46, rotation=270, scale={0.50, 0.50}},
    {x=0.03, z=0.59, col=5.91, row=3.47, rotation=0, scale={0.39, 0.39}},
    {x=-1.41, z=-2.02, col=8.52, row=4.91, rotation=90, scale={1.07, 0.36}},
    {x=-1.41, z=-4.00, col=10.50, row=4.91, rotation=90, scale={2.14, 0.31}},
    {x=-1.95, z=-4.61, col=11.11, row=5.45, rotation=180, scale={2.14, 0.36}},
    {x=-2.02, z=-1.56, col=8.06, row=5.52, rotation=180, scale={1.07, 0.29}},
    {x=-2.02, z=-0.41, col=6.91, row=5.52, rotation=180, scale={1.07, 0.36}},
    {x=-2.98, z=-5.42, col=11.92, row=6.48, rotation=90, scale={0.50, 0.50}},
    {x=-3.86, z=-3.02, col=9.52, row=7.36, rotation=90, scale={0.79, 0.79}},
    {x=-3.88, z=-0.48, col=6.98, row=7.38, rotation=180, scale={1.07, 0.39}},
    {x=-4.39, z=-4.90, col=11.40, row=7.89, rotation=90, scale={2.14, 0.31}},
    {x=-4.42, z=-1.08, col=7.58, row=7.92, rotation=90, scale={2.14, 0.29}},
    {x=-4.86, z=-2.98, col=9.48, row=8.36, rotation=0, scale={2.14, 1.10}},
  },
  lights = {
    {x=1.87, z=0.52, col=5.98, row=1.63},
    {x=-0.46, z=0.24, col=6.26, row=3.96},
    {x=-1.86, z=-1.38, col=7.88, row=5.36},
  },
}

-- The guide's column and row of a point in model squares.
function IAMapPlacement.guideOf(def, x, z)
  return def.guide.col0 - z, def.guide.row0 - x
end

-- The table position (x, z) of a point given in guide columns and rows.
function IAMapPlacement.tableOf(def, col, row)
  local l = def.layout
  return l.x + l.square * (col - (l.cols + 1) / 2), l.z - l.square * (row - (l.rows + 1) / 2)
end
