-- An original practice map for the tests and the tactics engine: not from the game or the mod. It has every kind of
-- square, a walled room behind a door, a wall run, two doors, deployment points of each colour, terminals, crates and mission tokens.
IAMap.define{
  id = 'training-yard', name = 'Training yard', mission = nil,
  trust = 'tested', how = 'made up by Buddy for testing', sure = 'high',
  rows = {
    '###......###',
    '##........##',
    '#....bb....#',
    '.....bb..dd.',
    '..........d.',
    '....xx......',
    '#..........#',
    '##...##...##',
  },
  walls = {'3,2 S', '4,2 S', '6,2 S', '7,2 S', '8,2 S', '9,2 S', '10,2 S', '3,4 E', '3,5 E', '8,6 S', '9,6 S'},
  doors = {
    {id='door-north', at='5,2 S'},
    {id='door-east', at='11,7 W', colour='red'},
  },
  points = {
    {kind='entrance', at='1,4'},
    {kind='deployment', id='green', colour='green', at='7,1'},
    {kind='deployment', id='yellow', colour='yellow', at='12,4'},
    {kind='deployment', id='red', colour='red', at='9,8'},
    {kind='deployment', id='blue', colour='blue', at='3,8'},
    {kind='terminal', id='terminal-red', colour='red', at='10,2', blocks=true},
    {kind='terminal', id='terminal-blue', colour='blue', at='2,6', blocks=true},
    {kind='crate', at='5,7'},
    {kind='token', id='mission-1', colour='neutral', at='8,5'},
  },
}
