// Testes da função pura de escolha: nenhum player real é acessado.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const context = {};
vm.createContext(context);
// A diretiva .pragma library é específica do QML. Removê-la permite executar
// o MESMO arquivo no Node, dentro de um contexto separado, sem duplicar a regra.
vm.runInContext(fs.readFileSync(__dirname + '/selection.js', 'utf8').replace('.pragma library', ''), context);
const choose = context.chooseId;
const spotify = 'org.mpris.MediaPlayer2.spotify';
const browser = 'org.mpris.MediaPlayer2.chromium.instance42';
const vlc = 'org.mpris.MediaPlayer2.vlc';
const p = (id, playing) => ({id, playing});
// Casos: vazio, dedicado vs navegador, manual, pausa, múltiplos tocando,
// desconexão do manual e fallback para o único sobrevivente.
assert.equal(choose([], '', ''), '');
assert.equal(choose([p(browser, true), p(spotify, true)], browser, ''), spotify);
assert.equal(choose([p(browser, true), p(spotify, true)], spotify, browser), browser);
assert.equal(choose([p(browser, false), p(spotify, false)], spotify, ''), spotify);
assert.equal(choose([p(vlc, true), p(spotify, true)], spotify, ''), spotify);
assert.equal(choose([p(browser, false), p(vlc, true)], spotify, spotify), vlc);
assert.equal(choose([p(browser, false)], spotify, ''), browser);
console.log('7 cenários de seleção: OK');
