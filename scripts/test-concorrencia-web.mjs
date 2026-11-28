import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtemp, readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, resolve, sep } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const host = '127.0.0.1';
const projeto = 'demo-jl-serralheria';
const [candidato, buildWeb] = process.argv.slice(2);
assert(candidato && buildWeb, 'Informe o candidato já testado e a pasta do build Web de integração.');
assert.equal(process.env.FIRESTORE_EMULATOR_HOST, host + ':8080');
assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, host + ':9099');
const regras = await readFile(candidato);
const hash = createHash('sha256').update(regras).digest('hex');
assert.equal(hash, (await readFile(candidato + '.sha256', 'utf8')).trim());
const {OWNER_UID} = JSON.parse(await readFile(new URL('emulator-owner.json', import.meta.url), 'utf8'));
const admin = {'Content-Type': 'application/json', Authorization: 'Bearer owner'};

const regrasInstaladas = await fetch(
  'http://' + host + ':8080/emulator/v1/projects/' + projeto + ':securityRules',
  {
    method: 'PUT', headers: admin, body: JSON.stringify({
      rules: {files: [{name: 'firestore.rules', content: regras.toString('utf8')}]},
    }),
  },
);
assert.equal(regrasInstaladas.status, 200, await regrasInstaladas.text());
const cadastro = await fetch(
  'http://' + host + ':9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo',
  {
    method: 'POST', headers: admin, body: JSON.stringify({
      localId: OWNER_UID, email: 'revisao-web@example.test',
      password: 'senha-ficticia-web', returnSecureToken: true,
    }),
  },
);
assert.equal(cadastro.status, 200, await cadastro.text());
const legado = await fetch(
  'http://' + host + ':8080/v1/projects/' + projeto + '/databases/(default)/documents/clientes/clienteAntigo',
  {
    method: 'PATCH', headers: admin, body: JSON.stringify({fields: {
      nome: {stringValue: 'Cadastro legado'}, operacao_criacao: {stringValue: 'clienteAntigo'},
    }}),
  },
);
assert.equal(legado.status, 200, await legado.text());

const dist = resolve(buildWeb);
const tipos = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json', '.wasm': 'application/wasm', '.ttf': 'font/ttf',
};
const server = createServer(async (req, res) => {
  const entrada = new URL(req.url, 'http://' + host).pathname;
  const arquivo = resolve(dist, '.' + (entrada === '/' ? '/index.html' : entrada));
  if (!arquivo.startsWith(dist + sep)) {
    res.writeHead(404).end();
    return;
  }
  try {
    const dados = await readFile(arquivo);
    res.writeHead(200, {'Content-Type': tipos[extname(arquivo)] ?? 'application/octet-stream'});
    res.end(dados);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((ok) => server.listen(0, host, ok));

async function aguardar(fn, descricao, limite = 20000) {
  const ate = Date.now() + limite;
  while (Date.now() < ate) {
    const resultado = await fn();
    if (resultado) return resultado;
    await sleep(150);
  }
  throw new Error('Tempo limite ao aguardar ' + descricao);
}

let chrome;
let ws;
const eventos = [];
try {
  const perfil = await mkdtemp(join(tmpdir(), 'jl-concorrencia-chrome-'));
  const executavel = process.env.CHROME_PATH ??
    (process.platform === 'win32' ? 'C:/Program Files/Google/Chrome/Application/chrome.exe' : 'google-chrome');
  chrome = spawn(executavel, [
    '--headless=new', '--disable-gpu', '--no-first-run', '--disable-background-networking',
    '--remote-debugging-port=0', '--user-data-dir=' + perfil, 'about:blank',
  ], {windowsHide: true, stdio: 'ignore'});
  let falhaChrome;
  chrome.on('error', (erro) => { falhaChrome = erro; });
  chrome.once('exit', (codigo) => {
    falhaChrome = new Error('O processo do Chrome encerrou com código ' + codigo);
  });
  const porta = await aguardar(async () => {
    if (falhaChrome) throw falhaChrome;
    const info = await readFile(join(perfil, 'DevToolsActivePort'), 'utf8').catch(() => '');
    return info.split(/\r?\n/)[0];
  }, 'porta de automação do Chrome');
  const abas = await (await fetch('http://' + host + ':' + porta + '/json/list', {
    signal: AbortSignal.timeout(5000),
  })).json();
  ws = new WebSocket(abas.find((aba) => aba.type === 'page').webSocketDebuggerUrl);
  await new Promise((ok, falha) => {
    const tempo = setTimeout(() => falha(new Error('Tempo limite ao conectar ao DevTools')), 5000);
    ws.addEventListener('open', () => { clearTimeout(tempo); ok(); }, {once: true});
    ws.addEventListener('error', (erro) => { clearTimeout(tempo); falha(erro); }, {once: true});
  });

  let seq = 0;
  const pendentes = new Map();
  ws.addEventListener('message', ({data}) => {
    const mensagem = JSON.parse(data);
    if (mensagem.id) {
      const resposta = pendentes.get(mensagem.id);
      if (!resposta) return;
      pendentes.delete(mensagem.id);
      if (mensagem.error) resposta.rejeitar(new Error(mensagem.error.message));
      else resposta.resolver(mensagem.result);
    } else if (mensagem.method === 'Runtime.exceptionThrown') {
      eventos.push(mensagem.params.exceptionDetails.exception?.description ?? mensagem.params.exceptionDetails.text);
    }
  });
  function cdp(method, params = {}) {
    return new Promise((resolver, rejeitar) => {
      const id = ++seq;
      const tempo = setTimeout(() => {
        pendentes.delete(id);
        rejeitar(new Error('Tempo limite no DevTools ao executar ' + method));
      }, 8000);
      pendentes.set(id, {
        resolver: (valor) => { clearTimeout(tempo); resolver(valor); },
        rejeitar: (erro) => { clearTimeout(tempo); rejeitar(erro); },
      });
      ws.send(JSON.stringify({id, method, params}));
    });
  }
  await cdp('Runtime.enable');
  await cdp('Network.enable');
  const url = 'http://' + host + ':' + server.address().port + '/';
  await cdp('Page.navigate', {url});
  let redeAplicada = 'ligada';
  let segundaAba;
  const resultado = await aguardar(async () => {
    const resposta = await cdp('Runtime.evaluate', {
      expression: `document.documentElement && [
        document.documentElement.dataset.erro,
        document.documentElement.dataset.resultado,
        document.documentElement.dataset.rede,
        document.documentElement.dataset.operacaoRede,
        document.documentElement.dataset.duasAbas,
      ]`,
      returnByValue: true,
    });
    const [erro, testes, rede, operacao, abas] = resposta.result.value ?? [];
    if (erro) throw new Error(erro);
    if (abas === 'iniciar' && !segundaAba) {
      segundaAba = await cdp('Target.createTarget', {url: url + '?aba=consulta'});
    }
    if (rede && rede !== redeAplicada) {
      if (rede === 'ligada') {
        assert.match(operacao, /^[a-zA-Z0-9]{20}$/);
        const doc = await fetch(
          'http://' + host + ':8080/v1/projects/' + projeto + '/databases/(default)/documents/clientes/' + operacao,
          {headers: admin, signal: AbortSignal.timeout(5000)},
        );
        assert.equal(doc.status, 404, 'O servidor recebeu uma gravação com a rede bloqueada');
      }
      await cdp('Network.setBlockedURLs', {urls: rede === 'desligada' ? ['http://' + host + ':8080/*'] : []});
      await cdp('Runtime.evaluate', {
        expression: 'document.documentElement.dataset.redeAplicada = ' + JSON.stringify(rede),
      });
      redeAplicada = rede;
    }
    return testes;
  }, 'cenários de gravação no navegador', 90000);
  console.log(resultado);
  console.log('Candidato no Chrome SHA-256:', hash);
} catch (erro) {
  console.error(erro);
  for (const evento of eventos.slice(-5)) console.error(evento);
  process.exitCode = 1;
} finally {
  ws?.close();
  chrome?.kill();
  server.closeAllConnections();
  server.close();
}
