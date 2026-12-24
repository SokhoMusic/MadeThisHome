// Run with node Tests/guest.cjs. No credentials or live endpoints.
const fs = require('node:fs')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const script = fs.readFileSync('Portable/ui/app.js','utf8')
const requested = []
const scope = vm.createContext({
  epoch: 1,
  rpc: async path => {
    requested.push(path)
    if (path === 'devices/denied') throw Error('Forbidden')
    return JSON.stringify({name:'Датчик', type:'devices.types.sensor'})
  }
})
vm.runInContext(script.slice(script.indexOf('function normalizeHomes'),script.indexOf('function extraControls')),scope)
vm.runInContext(script.slice(script.indexOf('function rooms()'),script.indexOf('function period()')),scope)
async function test(){
  scope.data = await scope.completeDirectory({
    households:[{id:'one',rooms:['r1']}],
    shared_households:[{id:'two',rooms:[{id:'r2',device_ids:['ref','denied','ref','actions','../bad']}],groups:['group']}],
    rooms:[{id:'r1',devices:['fridge']},{id:'r2',name:'Зал',devices:['lamp']}],
    devices:[{id:'fridge',name:'Холодильник'},{id:'lamp',name:'Лампа'}],
    groups:[{id:'group',devices:['lamp',{device_id:'socket',name:'Розетка'}]}]
  },1)
  assert.deepEqual(requested.sort(),['devices/denied','devices/ref'])
  const ids = house => {
    scope.house = house
    return Array.from(scope.rooms().flatMap(r=>r.items),d=>d.id).sort()
  }
  assert.deepEqual(ids('one'),['fridge'])
  assert.deepEqual(ids('two'),['lamp','ref','socket'])
  console.log('Shared rooms, groups, references, deduplication and denial passed')
}
test().catch(error=>{console.error(error);process.exitCode=1})
