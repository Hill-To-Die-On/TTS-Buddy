-- Imperial Assault 3D (Workshop 1595192931): Buddy's table profile, drafted from the cached save offline on
-- 11 November 2026. Buddy's own survey (tts/workshop/survey.lua) was run over the save's 143 top-level objects as a
-- fake table, plus a read of the global script and the bags' contents. Nothing here is copied from the mod's books or
-- images: these are names, GUIDs, positions and the numbers its scripts use.
-- The mod has never been loaded on this PC, so none of its 1,553 assets (map models, images, PDFs) are cached.
-- Every mapping says how it was worked out and how sure it is.
IAProfile = {
  id = 'imperial-assault-3d-1595192931',
  workshopId = '1595192931',
  name = 'Imperial Assault 3D',
  trust = 'drafted',
  surveyed = '2026-11-11',
  saved = {tts='v13.2.2', date='2023-01-30', how='save header', sure='high'},
  survey = {objects=143, contained=1579, pageBytes=26579, seconds=1.4, how='offline survey of the cached save', sure='high',
    note='one page of 26.6 KB covers every top-level object; counting everything inside bags and decks gives 1,579'},
  -- Corrected 12 November: the first count matched file names wrongly (the cache puts the ugc number, all digits,
  -- just before the hash). 84 were cached before The User loaded the mod on 12 November; 335 just after.
  assetsCached = {count=335, of=1555, before=84, checked='2026-11-12', how='every asset hash in the save matched against the end of each cached file name', sure='high',
    missing='the Rules Reference Guide and Legends of the Alliance (other states of the Learn to Play PDF), the Aftermath map model and its tiles, the flat Aftermath image'},

  -- Seats. The Rebels sit along the +z side, the games master at Black on the -z side.
  seats = {
    Blue = {side='rebel', hand='cf2cba', handAt={x=14.22, z=75.31}, mat='336e97', how='hand zone colour and "Rebel Blue" playmat', sure='high'},
    Green = {side='rebel', hand='815035', handAt={x=-68.06, z=73.27}, mat='84301a', how='hand zone colour and "Rebel Green" playmat', sure='high'},
    Red = {side='rebel', hand='d854d9', handAt={x=-22.59, z=74.85}, mat='639cc0', how='hand zone colour and "Rebel Red" playmat', sure='high'},
    Purple = {side='rebel', hand='848d34', handAt={x=54.96, z=76.72}, mat='04a641', how='hand zone colour and "Rebel Purple" playmat', sure='high'},
    Black = {side='imperial', gm=true, hand='0fd49a', handAt={x=-28.48, z=-102.19}, mat='3a15c9', how='hand zone colour, "Imperial Playmat", and the global script, which lets only Black use the Imperial controls', sure='high'},
  },
  -- Black's fog of war covers the Imperial side: the GM Only Objects bag, the campaign logs and the reference cards
  -- sit inside it, hidden from the Rebel colours.
  gmArea = {fog='c64d1a', x=35.36, z=-70.61, width=46.29, depth=45, how='FogOfWarTrigger coloured Black, and its bounds', sure='high'},

  -- The mod's scripted controls, in the global script. Buddy as games master must act as Black.
  controls = {
    threatUp = {global='ThreatAdd', colour='Black'}, threatDown = {global='ThreatSub', colour='Black'},
    threatLevelUp = {global='ThreatLevelAdd', colour='Black', note='cycles 2 to 6'},
    endOfRound = {global='EndofRound', colour='Black', note='readies activation tokens, adds the threat level to threat, advances the round'},
    read = {threat='getThreat', round='getRound', threatLevel='getThreatLevel'},
    loadMap = {global='LoadMap', note='called by the button a story or side-mission card gets when it leaves its deck: places the map, then its doors, crates, terminals and tokens'},
    clearMap = {global='clearmap', note='removes the map and its pieces and resets round and threat'},
    deploy = {global='Spawn', note='a deployment card\'s button spawns its group\'s figure tokens with health bars; White is refused'},
    dice = {global='CardRoller', note='rolls a card\'s dice on the dice tray and announces the totals; faces in Die_Reference'},
    how = 'global script functions and the notebook\'s "Color Matters" tab', sure = 'high',
  },

  -- Campaign content, one bag per box. Each holds that box's story, side-mission, agenda, reward, supply, item and
  -- deployment decks, hero sheets and Imperial class decks.
  campaignBags = {
    {name='The Core Set', guid='b259c7'}, {name='Twin Shadows', guid='24e2cc'}, {name='Return to Hoth', guid='8f2753'},
    {name='The Bespin Gambit', guid='2a2d73'}, {name='Jabbas Realm', guid='f410dc'}, {name='Heart of the Empire', guid='d41f77'},
    {name='Tyrants of Lothal', guid='54ff8d'}, {name='Ally and Villain Packs', guid='c9c282'},
    how = 'bag names and contents', sure = 'high',
  },
  core = {
    storyDeck = '76dab9', redSideMissions = '28603b', greenSideMissions = '90b217', greySideMissions = '391b3a', rewards = '4d680d',
    supply = 'a15067', items = {'76853b', '88a7d4', '92fe37'}, rebelDeployment = '0f1bc1', imperialDeployment = '616c5e', mercenaryDeployment = '0b19f1',
    imperialClasses = {'e7ffda', 'ff29a8', 'f58524'},
    agendas = {'24e5ad', '6a6f0c', '8d90ca', '55e5e4', '9831b8', '1b5d64', 'b39735'},
    heroSheets = {Gaarkhan='9f0967', ['Jyn Odan']='330dd1', ['Mak Eshkarey']='9023d2', ['Diala Passil']='7332ff', ['Fenn Signis']='2b6bad', ['Gideon Argus']='a4bd71'},
    how = 'contents of The Core Set bag, by deck description', sure = 'high',
  },
  campaignLogs = {bag='ac4168', findBy='log name inside the bag, never by GUID: eda22b is shared by five of the seven logs', logs={'Core', 'Jabba\'s Realm', 'Return to Hoth', 'Heart of the Empire', 'Twin Shadows (mini)', 'The Bespin Gambit (mini)', 'Tyrants of Lothal (mini)'},
    how = 'bag contents; each log token\'s script builds a sheet of checkboxes, counters and text boxes and saves it with the table', sure = 'high'},
  heroClassDecks = {bag='a4c010', count=25, how='bag contents', sure='high'},
  heroObjects = {bag='00e95b', how='bag name', sure='medium'},

  -- What the games master holds that the Rebels mustn't see.
  hidden = {
    {what='mission pieces held back until a mission calls for them', where='GM Only Objects bag 0cd670, inside Black\'s fog of war'},
    {what='the agenda decks (each three cards; some start side missions)', where='inside each campaign bag'},
    {what='the Imperial class decks', where='inside each campaign bag'},
    {what='the order of the story, side-mission, reward and item decks', where='inside each campaign bag'},
    {what='anything in Black\'s hand zone', where='hand zone 0fd49a'},
    how = 'bag contents, the fog of war and the hand zones; the mod keeps no secret in the Rebel hand zones', sure = 'medium',
  },

  -- Pieces and trackers.
  pieces = {
    doors = {bag='806bf0'}, terminals = {bag='c4c6e2'}, crates = {bag='15daae'}, missionTokens = {bag='0da9b7'}, entranceToken = {bag='f6fa05'},
    factionTokens = {green='029b47', yellow='cfb524', red='60621b', blue='060544'},
    damage = {bag='981897'}, strain = {bag='f50c6c'},
    conditions = {imperialSide={hidden='d2ea18', focused='9d3e1b', bleeding='5980c8', stunned='a530b6', weakened='e00af4'},
      rebelSide={hidden='98e66e', focused='46a88c', bleeding='eb81fa', stunned='fe4c56', weakened='7d3c4c'}},
    groupColours = {grey='837347', magenta='56bd46', black='18f8a4', teal='d4b5f4'},
    diceBags = {imperialSide={yellow='822b9f', blue='2b235f', green='02cc53', red='5e0e7e', black='f66473', white='a606dd'},
      rebelSide={yellow='9e877b', blue='7c8ebe', green='302155', red='037754', black='33fb26', white='f7410a'}},
    diceTray = 'b7da53', menu = '78932d',
    how = 'top-level object names and positions; each side has its own set of condition and dice bags', sure = 'high',
  },
  trackers = {threat='global UI "Threatvalue" (0 to 20)', threatLevel='global UI "ThreatLevelvalue" (2 to 6)', round='global UI round (1 to 20)',
    credits='Rebel credit counter, steps of 25', xp='global XPUp', how='global script and the notebook', sure='high'},

  pdfs = {
    {name='Learn to Play', guid='3e28aa', note='its other states are the Rules Reference Guide (0393fb) and Legends of the Alliance (145036)'},
    {name=nil, guid='26245a', at={x=69, z=-84}, is='the mod\'s own guide to its controls (three pages)', note='viewed 12 November; not the Campaign Guide'},
    {name=nil, guid='c80a66', at={x=40.5, z=-32.48}, is='a map sheet for one extra mission (two pages)', note='viewed 12 November; not the Campaign Guide'},
    how = 'survey (PDF URL from the object data), then the cached files viewed on 12 November', sure = 'high',
  },

  -- The map table in the global script (Maps): 211 entries, 135 in use. 116 are whole 3D map models taken from a set
  -- bag by mission name; 19 (Heart of the Empire and the tutorial) are flat images spawned as tiles, with door, crate
  -- and token positions in the entry.
  mapTable = {
    entries = 211, active = 135, models3d = 116, images2d = 19,
    bags = {C3D='60e8b6', H3D='a7d880', AV3D='1ffb5d', TS3D='e5458b', BG3D='928c1c', JR3D='6da267', HE3D='0cd670', L3D='22789e', IACP3D='4c337c', R1='41c39e'},
    fields = 'model set code or image URL, table position, rotation, scale, surface; for images also door positions and health, crates, mission tokens, faction tokens and terminals',
    how = 'parsed from the global script', sure = 'high',
  },

  -- Unit numbers from the global script's Cards table: health, endurance (heroes), figures per group, and the dice
  -- its card roller uses (attack yellow, blue, green, red; defence black, white). Speed, deployment cost, threat cost
  -- and abilities are only on the card images. Those for the Core Set units the tactics use were read from the cached
  -- cards on 12 November and are in tactics/units.lua (test/ia-units.lua); they agree with every number here. The
  -- size field is the mod's own and looks like a token size, not a figure's base.
  unitsHow = 'global script Cards table (fields 4 to 7)', unitsSure = 'high',
  units = {
    ['Stormtrooper'] = {health=3, group=3, attack={'blue','green'}, defence={'black'}},
    ['Stormtrooper Elite'] = {health=5, group=3, attack={'blue','green'}, defence={'black'}},
    ['E-Web Engineer'] = {health=5, group=1, size='1x2', attack={'yellow','blue','red'}, defence={'black'}},
    ['E-Web Engineer Elite'] = {health=7, group=1, size='1x2', attack={'yellow','blue','red'}, defence={'black'}},
    ['Imperial Officer'] = {health=3, group=1, attack={'yellow','blue'}, defence={'white'}},
    ['Imperial Officer Elite'] = {health=5, group=1, attack={'yellow','blue'}, defence={'white'}},
    ['Probe Droid'] = {health=5, group=1, attack={'yellow','yellow','blue'}, defence={'black'}},
    ['Probe Droid Elite'] = {health=7, group=1, attack={'yellow','yellow','blue'}, defence={'black'}},
    ['Royal Guard'] = {health=8, group=2, attack={'yellow','red'}, defence={'black'}},
    ['Royal Guard Elite'] = {health=10, group=2, attack={'yellow','red'}, defence={'black'}},
    ['Royal Guard Champion'] = {health=13, group=1, attack={'yellow','green','red'}, defence={'black','white'}},
    ['General Weiss'] = {health=15, group=1, size='2x3', attack={}, defence={'black','black'}, note='its attack dice are not in this field'},
    ['AT-ST'] = {health=15, group=1, size='2x3', attack={'blue','red','red'}, defence={'black','black'}},
    ['Darth Vader'] = {health=16, group=1, attack={'yellow','red','red'}, defence={'black','black'}},
    ['Nexu'] = {health=6, group=1, size='2x2', attack={'green','red'}, defence={'white'}},
    ['Nexu Elite'] = {health=8, group=1, size='2x2', attack={'green','red'}, defence={'white'}},
    ['Trandoshan Hunter'] = {health=6, group=2, attack={'blue','green'}, defence={'black'}},
    ['Trandoshan Hunter Elite'] = {health=8, group=2, attack={'blue','green'}, defence={'black'}},
    ['IG-88'] = {health=10, group=1, attack={}, defence={'black'}, note='its attack dice are not in this field'},
  },
  heroesHow = 'global script Cards table; a hero\'s attack depends on the weapon carried, so only health, endurance and defence are given', heroesSure = 'high',
  heroes = {
    ['Gideon Argus'] = {health=10, endurance=5, defence={'black'}},
    ['Fenn Signis'] = {health=12, endurance=4, defence={'black'}},
    ['Diala Passil'] = {health=12, endurance=5, defence={'white'}},
    ['Mak Eshkarey'] = {health=10, endurance=5, defence={'white'}},
    ['Jyn Odan'] = {health=10, endurance=4, defence={'white'}},
    ['Gaarkhan'] = {health=14, endurance=4, defence={'black'}},
  },

  -- The first mission.
  aftermath = {
    -- Found at run time by name and container, never by GUID: 109 GUIDs inside the mod's bags are shared between objects
    -- (the audit in docs/notes/imperial-assault-mod-features.md), and TTS reassigns a clashing one when the object comes out.
    -- The GUIDs are kept only as hints and are unreliable.
    storyCard = {name='Aftermath', inDeck='Story Cards', guidHint='683749', hintReliable=false}, storyDeck = '76dab9',
    map = {model={name='Aftermath', inBag='Core 3D', guidHint='3f7997', hintReliable=false}, bag='60e8b6', table={x=-1.50, y=1.37, z=5.50, rotY=270, scale=1.40}, surface='Forest'},
    flatImage = {tile='6f1cdc', bag='466484', note='a flat image of the map kept as a fallback in the Maps bag; not cached'},
    how = 'story card and map model found by name and bag at run time (the GUIDs are shared hints), the map table entry and the Core 3D bag', sure = 'high',
    note = 'the map model is built from tile models with a door, four terminals, three crates and other markers attached; see maps/aftermath-placement.lua',
    mission = 'missions/aftermath.lua, drafted 12 November from the mission entry in the Learn to Play guide and checked against the Core Campaign Guide',
    grid = {file='maps/aftermath.lua', from='the mission map in the Core Campaign Guide (page 4), read 12 November', placed=false,
      note='the grid exists, and the tactics engine plays the mission on it, but it is not placed on the TTS table yet: the mod\'s 3D Aftermath model has four terminals and fits the guide\'s layout (the audit in docs/notes/imperial-assault-mod-features.md), but its markers have not yet been lined up with the grid on a live load, so squares are not mapped to table positions; see the grid file\'s alignment note'},
  },

  notebook = {'Notes', 'Author', 'LOTA', 'Cleanup', 'Mission Setup', 'Conditions', 'Color Matters', 'Fog of War', 'Rebel Upgrade Stage', 'Button on cards', 'Tutorial', 'Timer', 'Unwounding', 'Second Activation Token'},
}
