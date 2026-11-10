import test from 'node:test';
import assert from 'node:assert/strict';
import {flammeRougeFinish, flammeRougeRound, historyRecord} from '../src/history.js';
import {validateView} from '../src/flamme-rouge.js';
test('Flamme Rouge history keeps the public race and nothing from Buddy\'s private view',()=>{
 const view=validateView({ok:true,protocol:1,game:'flamme-rouge',matchId:'fr-1',revision:40,phase:'finished',status:'running',busy:false,round:9,waitingFor:'nothing',
  track:{length:30,startArea:5,finishLine:25},riders:[{id:'buddy-S',team:'buddy',kind:'S',pos:28,lane:1},{id:'human-R',team:'human',kind:'R',pos:26,lane:1}],
  you:{hand:{rider:'R',cards:[11,12,13]},committed:{R:14},decks:{R:{draw:15,recycled:[16,17]}}},
  lastRound:{round:9,moves:[{rider:'buddy-S',card:5,from:23,to:28}],exhausted:['human-R']},winner:'buddy',finishOrder:['buddy-S','human-R']});
 const round=flammeRougeRound(view,'2026-01-02T00:00:00Z');
 assert.deepEqual(round,{time:'2026-01-02T00:00:00Z',game:'flamme-rouge',type:'round',matchId:'fr-1',revision:40,round:9,moves:[{rider:'buddy-S',card:5,from:23,to:28}],exhausted:['human-R'],winner:'buddy'});
 const finish=flammeRougeFinish(view,'2026-01-02T00:00:00Z');
 assert.deepEqual(finish.finishOrder,['buddy-S','human-R']);
 assert.equal(finish.winner,'buddy');
 assert.doesNotMatch(JSON.stringify([round,finish]),/\b1[1-7]\b|hand|committed|decks|recycled/);
});
test('turn history includes only public fields',()=>{const record=historyRecord({matchId:'m',revision:3,phase:'playing',activeSeat:'human',scores:{human:1,buddy:2},status:'running',lastAction:{seat:'buddy',card:'Boost',effect:''},hand:[{card:'Jam'}],humanHand:['Charge'],prompt:'private'},'2026-11-09T00:00:00Z');assert.deepEqual(record,{time:'2026-11-09T00:00:00Z',matchId:'m',revision:3,phase:'playing',activeSeat:'human',scores:{human:1,buddy:2},status:'running',lastAction:{seat:'buddy',card:'Boost',effect:''},winner:null});assert.doesNotMatch(JSON.stringify(record),/Jam|Charge|private/);});
