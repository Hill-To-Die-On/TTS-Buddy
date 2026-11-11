-- Aftermath, the Core Set's first mission: where its pieces sit, NOT yet a playable grid.
-- Read offline on 11 November 2026 from the map model in the cached save (Core 3D bag 60e8b6, model 3f7997). The model
-- is built from tile models plus attached markers. Positions are in squares on the model's own grid: one square is
-- 30/7 of its local units, square centres fall on half-squares, and x and z are as the model has them (not yet turned
-- to the table). What is missing: each tile's footprint (which squares it covers, its walls and terrain). That needs
-- the tile meshes or images, and none are cached because the mod has never been loaded here. With a live load (TTS
-- caches them) the footprints can be read and the grid written in maps/FORMAT.md format as maps/aftermath.lua.
-- flipped means the tile is turned face down (its other side up). Scenery pieces are unnamed models of the given scale.
IAMapPlacement = IAMapPlacement or {}
IAMapPlacement.aftermath = {
  mission = 'Aftermath', model = '3f7997', squareUnits = 30/7,
  trust = 'drafted', how = 'map model attachments in the cached save, positions divided by the square size', sure = 'high',
  missing = 'tile footprints: walls, blocking and difficult terrain, and which squares exist',
  tiles = {
    {name='Core 22', x=0.04, z=0.02, rotation=270, flipped=false},
    {name='Core 18', x=11.05, z=1.00, rotation=180, flipped=true},
    {name='Core 20', x=0.04, z=-3.99, rotation=90, flipped=true},
    {name='Core 18', x=-4.95, z=1.01, rotation=270, flipped=true},
    {name='Core 29', x=0.04, z=3.01, rotation=180, flipped=false},
    {name='Core 18', x=-6.95, z=3.00, rotation=0, flipped=true},
    {name='Tyrants of Lothal 7', x=-4.96, z=4.01, rotation=0, flipped=true},
    {name='Core 23', x=4.04, z=3.04, rotation=180, flipped=true},
    {name='Core 34', x=4.03, z=0.03, rotation=270, flipped=false},
    {name='Core 35', x=4.06, z=-1.97, rotation=90, flipped=false},
    {name='Tyrants of Lothal 11', x=4.06, z=-2.99, rotation=0, flipped=false},
    {name='Core 39', x=5.07, z=-2.98, rotation=0, flipped=true},
    {name='Core 18', x=-4.94, z=6.01, rotation=90, flipped=true},
    {name='Tyrants of Lothal 6', x=7.07, z=-3.98, rotation=270, flipped=true},
    {name='Core 18', x=8.06, z=-5.98, rotation=270, flipped=true},
    {name='Core 7', x=8.05, z=0.00, rotation=270, flipped=true},
    {name='Core 18', x=10.07, z=-3.99, rotation=180, flipped=true},
  },
  markers = {
    {name='Portal', x=0.03, z=-1.99, square={0, -2}, rotation=270},
    {name='Portal', x=0.03, z=2.01, square={0, 2}, rotation=270},
    {name='Door', x=5.09, z=-3.06, square={5, -3}, rotation=180},
    {name='Crate', x=8.50, z=-2.48, square={8.5, -2.5}, rotation=0},
    {name='Blue Terminal', x=-2.32, z=-4.64, square={-2.5, -4.5}, rotation=270},
    {name='Green Terminal', x=-0.50, z=0.53, square={-0.5, 0.5}, rotation=270},
    {name='Crate', x=2.50, z=-2.47, square={2.5, -2.5}, rotation=0},
    {name='Red Terminal', x=5.50, z=1.52, square={5.5, 1.5}, rotation=270},
    {name='Crate', x=5.51, z=4.53, square={5.5, 4.5}, rotation=0},
    {name='Red Battle Droid', x=2.56, z=1.67, square={2.5, 1.5}, rotation=180},
    {name='Green Battle Droid', x=-1.44, z=-1.44, square={-1.5, -1.5}, rotation=180},
    {name='Blue Battle Droid', x=2.45, z=-4.66, square={2.5, -4.5}, rotation=90},
  },
  scenery = {
    {kind='Custom_Model', x=0.03, z=0.59, rotation=0, scale={0.39, 0.39}},
    {kind='Custom_Model', x=-1.95, z=3.01, rotation=180, scale={1.00, 1.00}},
    {kind='Custom_Model', x=2.04, z=3.01, rotation=180, scale={1.00, 1.00}},
    {kind='Custom_Model', x=3.04, z=-3.00, rotation=180, scale={1.00, 1.00}},
    {kind='Custom_Model', x=3.03, z=-0.57, rotation=0, scale={2.14, 0.91}},
    {kind='Custom_Model', x=-0.03, z=3.95, rotation=270, scale={2.14, 1.18}},
    {kind='Custom_Model', x=3.96, z=1.11, rotation=90, scale={1.00, 1.00}},
    {kind='Custom_Model', x=3.99, z=-3.92, rotation=270, scale={2.14, 0.55}},
    {kind='Custom_Model', x=4.98, z=-0.58, rotation=0, scale={2.14, 0.93}},
    {kind='Custom_Token', x=-4.50, z=2.48, rotation=270, scale={0.90, 0.90}},
  },
}
