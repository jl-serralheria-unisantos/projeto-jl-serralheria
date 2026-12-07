// Teste isolado. Endereços fixos de loopback e projeto demo impedem acesso à produção.
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';

const project = 'demo-jl-serralheria';
const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:';
const firestore = 'http://127.0.0.1:8080';
const documents = firestore + '/v1/projects/' + project + '/databases/(default)/documents/';
const rulesUrl = firestore + '/emulator/v1/projects/' + project + ':securityRules';
const template = await readFile(new URL('../firestore.rules', import.meta.url), 'utf8');

async function authRequest(action, payload, expected = 200, admin = false) {
  const res = await fetch(auth + action + '?key=demo', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(admin ? { Authorization: 'Bearer owner' } : {}) },
    body: JSON.stringify(payload),
  });
  assert.equal(res.status, expected, action);
  return res.json();
}

async function installRules(content) {
  const res = await fetch(rulesUrl, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer owner' },
    body: JSON.stringify({ rules: { files: [{ name: 'firestore.rules', content }] } }),
  });
  assert.equal(res.status, 200, await res.text());
}

function candidateUid(content, buildUid) {
  assert(typeof buildUid === 'string' && buildUid.trim(), 'OWNER_UID ausente no build');
  const match = content.match(/function\s+ownerUid\(\)\s*\{\s*(?:\/\/[^\n]*\n\s*)*return\s+("(?:\\.|[^"\\])*")\s*;\s*\}/);
  assert(match, 'Candidato sem UID configurado');
  const uid = JSON.parse(match[1]);
  assert.equal(uid, buildUid, 'UID do candidato difere do build');
  return uid;
}

const [candidatePath, configPath] = process.argv.slice(2);
assert(candidatePath && configPath, 'Informe o candidato e o JSON usado no build.');
const bytes = await readFile(candidatePath);
const candidate = new TextDecoder('utf-8', {fatal: true, ignoreBOM: true}).decode(bytes);
const config = JSON.parse(await readFile(configPath, 'utf8'));
const uid = candidateUid(candidate, config.OWNER_UID);
assert.throws(() => candidateUid(template, uid), /sem UID/);
assert.throws(() => candidateUid(candidate, ''), /ausente/);
assert.throws(() => candidateUid(candidate, uid + '-outro'), /difere/);
assert.match(template, /return '';/);

const id = randomUUID();
const email = id + '@example.test';
const password = randomUUID();
const credentials = {email, password, returnSecureToken: true};
await authRequest('signUp', {...credentials, localId: uid}, 200, true);
const other = await authRequest('signUp', {...credentials, email: 'other-' + email});
await authRequest('signInWithPassword', {...credentials, password: randomUUID()}, 400);
const login = await authRequest('signInWithPassword', credentials);
assert.equal(login.localId, uid);

// O mesmo usuário entra por telefone no Auth Emulator para isolar a condição de provedor.
const phoneNumber = '+16505550123';
await authRequest('update', {localId: uid, phoneNumber}, 200, true);
const {sessionInfo} = await authRequest('sendVerificationCode', {phoneNumber});
const codesResponse = await fetch('http://127.0.0.1:9099/emulator/v1/projects/' + project + '/verificationCodes');
assert.equal(codesResponse.status, 200);
const {verificationCodes} = await codesResponse.json();
const code = verificationCodes.find(entry => entry.sessionInfo === sessionInfo).code;
const phone = await authRequest('signInWithPhoneNumber', {sessionInfo, code});
assert.equal(phone.localId, uid);


const raiz = `projects/${project}/databases/(default)/documents`;
const cliente = `clientes/${id}`;
const produto = `produtos/${id}`;
const servico = `servicos/${id}`;
const original = `orcamentos/${id}-original`;
const revisao2 = `orcamentos/${id}-r2`;
const revisao3 = `orcamentos/${id}-r3`;
const legado = `orcamentos/${id}-legado`;
const rascunho = `orcamentos/${id}-rascunho`;

const texto = (stringValue) => ({stringValue});
const inteiro = (valor) => ({integerValue: String(valor)});
const booleano = (booleanValue) => ({booleanValue});
const mapa = (fields) => ({mapValue: {fields}});
const agora = {timestampValue: '2026-01-10T12:00:00Z'};
const itens = {arrayValue: {values: [mapa({
  descricao: texto('Peça de teste'), quantidade: inteiro(1),
  valor_unitario: inteiro(100), tipo: texto('manual'), unidade: texto('un'),
})]}};
const snapshot = mapa({
  nome: texto('Cliente fictício'), telefone: texto('0000'), endereco: texto('Rua de teste'),
});
const proposta = {
  cliente_id: texto(id), cliente_snapshot: snapshot, data_criacao: agora,
  valor_total: inteiro(100), desconto: inteiro(0), status: texto('em_aberto'),
  validade_dias: inteiro(7), observacoes: texto('Interno'), itens,
};

async function firestoreRequest(method, path, token, expected, body) {
  const headers = {'Content-Type': 'application/json'};
  if (token) headers.Authorization = 'Bearer ' + token;
  const res = await fetch(path.startsWith(':') ? documents.slice(0, -1) + path : documents + path, {
    method, headers, body: body && JSON.stringify(body), signal: AbortSignal.timeout(10000),
  });
  const resposta = await res.json();
  assert.equal(res.status, expected, method + ' ' + path + ' ' + JSON.stringify(resposta));
  return resposta;
}

const ler = (path, token, status = 200) => firestoreRequest('GET', path, token, status);
const remover = (path, token, status) => firestoreRequest('DELETE', path, token, status);
const versoes = new Map();
const idCurto = (path) => path.split('/').at(-1);
const versionado = (path, fields) => ({
  operacao_criacao: texto(idCurto(path)), identidade_criacao: texto('a'.repeat(64)),
  versao_edicao: inteiro(1), ...fields,
});
const gravar = (path, credencial, fields, status = 200) =>
  credencial === 'owner'
    ? firestoreRequest('PATCH', path, credencial, status, {fields})
    : gravarLote(credencial, status, criar(path, fields));
const alterar = (path, fields, fieldPaths = Object.keys(fields)) => ({
  update: {
    name: raiz + '/' + path,
    fields: {versao_edicao: inteiro((versoes.get(path) ?? 0) + 1), ...fields},
  },
  updateMask: {fieldPaths: [...new Set([...fieldPaths, 'versao_edicao'])]},
  currentDocument: {exists: true},
});
const criar = (path, fields) => ({
  update: {name: raiz + '/' + path, fields: versionado(path, fields)},
  currentDocument: {exists: false},
});
async function gravarLote(token, status, ...writes) {
  const resultados = await firestoreRequest('POST', ':commit', token, status, {writes});
  if (status === 200) {
    for (const {update} of writes) {
      versoes.set(update.name.slice(raiz.length + 1), Number(update.fields.versao_edicao.integerValue));
    }
  }
  return resultados;
}

const colecoes = [cliente, produto, servico, original];
const token = login.idToken;
const semAcesso = [other.idToken, null, phone.idToken];

async function acessoNegado(path, credencial) {
  await ler(path, credencial, 403);
  await gravar(path + '-novo', credencial, proposta, 403);
  await gravarLote(credencial, 403, alterar(path, {nome: texto('Indevido')}));
  await remover(path, credencial, 403);
}

await installRules(template);
for (const path of colecoes) {
  for (const credencial of [token, ...semAcesso]) {
    await ler(path.split('/')[0], credencial, 403);
    await acessoNegado(path, credencial);
  }
}
try {
  await installRules(candidate);

  // Dados históricos pré-existentes são preparados apenas no emulador.
  const historico = {
    cliente_id: texto(id), status: texto('enviado'), valor_total: texto('100,00'), itens,
  };
  await gravar(legado, 'owner', historico);
  assert.deepEqual((await ler(legado, token)).fields, historico);
  await gravarLote(token, 403, alterar(legado, {itens: {arrayValue: {}}}));
  await remover(legado, token, 403);
  await gravarLote(token, 403, alterar(legado, {status: texto('em_aberto')}));
  await gravarLote(token, 200, alterar(legado, {status: texto('em_aberto'), emitido_em: agora}));
  assert.equal((await ler(legado, token)).fields.valor_total.stringValue, '100,00');

  for (const [path, campo] of [[cliente, 'arquivado'], [produto, 'ativo'], [servico, 'ativo']]) {
    const cadastroInicial = path === cliente
      ? {...snapshot.mapValue.fields, endereco: texto('  Rua de teste  ')}
      : {nome: texto('Cadastro fictício')};
    await gravar(path, token, cadastroInicial);
    for (const valor of [true, false, true]) {
      await gravarLote(token, 200, alterar(path, {[campo]: booleano(valor)}));
      const cadastro = (await ler(path, token)).fields;
      assert.equal(cadastro[campo].booleanValue, valor);
      assert.deepEqual(cadastro.nome, cadastroInicial.nome);
    }
    await remover(path, token, 403);
  }

  const novo = `orcamentos/${id}-validacoes`;
  await gravar(novo, token, proposta, 403);
  await gravarLote(token, 200, alterar(cliente, {arquivado: booleano(false)}));
  await gravarLote(token, 403, criar(novo, proposta), alterar(cliente, {arquivado: booleano(true)}));
  await gravar(novo, token, {...proposta, cliente_id: texto('ausente')}, 403);
  await gravar(novo, token, {...proposta, cliente_snapshot: mapa({nome: texto('Desatualizado'), telefone: texto('0000')})}, 403);
  await gravarLote(token, 403, alterar(cliente, {operacao_criacao: texto('outra')}));
  await gravarLote(token, 403, alterar(cliente, {identidade_criacao: texto('b'.repeat(64))}));
  await gravarLote(token, 403, alterar(cliente, {}, ['identidade_criacao']));
  const clienteInvalido = 'clientes/' + id + '-identidade-invalida';
  await gravar(clienteInvalido, token, {nome: texto('Fictício'), identidade_criacao: texto('invalida')}, 403);
  await gravarLote(token, 403, alterar(produto, {versao_edicao: inteiro(1), ativo: booleano(false)}));
  await gravarLote(token, 403, {
    update: {name: raiz + '/' + servico, fields: {ativo: booleano(false)}},
    updateMask: {fieldPaths: ['ativo']},
  });
  await gravar(original, token, proposta);
  await gravar(rascunho, token, proposta);
  await remover(rascunho, token, 403);
  const recibo = versionado(rascunho, {excluido: booleano(true)});
  recibo.versao_edicao = inteiro(2);
  await gravarLote(token, 200, {
    update: {name: raiz + '/' + rascunho, fields: recibo},
    currentDocument: {exists: true},
  });
  assert.deepEqual((await ler(rascunho, token)).fields, recibo);
  await gravarLote(token, 403, alterar(rascunho, {identidade_criacao: texto('b'.repeat(64))}));
  await remover(rascunho, token, 403);
  await gravar(novo, token, {...proposta, cliente_snapshot: mapa({nome: texto('Errado'), telefone: texto('0000')})}, 403);
  await gravarLote(token, 403, {
    update: {name: raiz + '/' + rascunho, fields: versionado(rascunho, proposta)},
  });
  await gravarLote(token, 200, alterar(cliente, {arquivado: booleano(true)}));
  await gravarLote(token, 200, alterar(original, {observacoes_para_cliente: texto('Revisada antes da emissão')}));
  const outroCliente = `clientes/${id}-outro`;
  await gravar(outroCliente, token, {...snapshot.mapValue.fields, arquivado: booleano(true)});
  await gravarLote(token, 403, alterar(original, {cliente_id: texto(idCurto(outroCliente))}));
  await gravarLote(token, 200, alterar(original, {}, ['observacoes_para_cliente']));
  await gravarLote(token, 200, alterar(original, {emitido_em: agora}));

  for (const campo of [
    {itens: {arrayValue: {}}},
    {valor_total: inteiro(500)},
    {desconto: inteiro(10)},
    {validade_dias: inteiro(14)},
    {cliente_id: texto('diferente')},
    {cliente_snapshot: mapa({nome: texto('Outro'), telefone: texto('111')})},
    {observacoes_para_cliente: texto('Indevido')},
    {data_criacao: {timestampValue: '2026-01-11T12:00:00Z'}},
    {emitido_em: {timestampValue: '2026-01-11T12:00:00Z'}},
    {revisao: inteiro(9)},
    {revisao_anterior_id: texto(id)},
  ]) {
    await gravarLote(token, 403, alterar(original, campo));
  }
  await gravarLote(token, 403, alterar(original, {}, ['emitido_em']));
  await remover(original, token, 403);
  for (const status of ['enviado', 'aprovado', 'recusado', 'em_aberto']) {
    await gravarLote(token, 200, alterar(original, {status: texto(status)}));
    const salvo = (await ler(original, token)).fields;
    assert.equal(salvo.status.stringValue, status);
    assert.deepEqual(salvo.emitido_em, agora);
  }
  await gravarLote(token, 403, alterar(original, {status: texto('desconhecido')}));

  const novaVersao = (path, anterior, numero) => criar(path, {
    ...proposta, revisao: inteiro(numero), revisao_anterior_id: texto(idCurto(anterior)),
  });
  const substituir = (path, por) => alterar(path, {substituido_por_id: texto(idCurto(por))});
  await gravarLote(token, 403, novaVersao(revisao2, original, 2));
  await gravarLote(token, 403, substituir(original, revisao2));
  await gravarLote(token, 403, novaVersao(revisao2, original, 3), substituir(original, revisao2));
  await gravarLote(token, 403, novaVersao(revisao2, original, 2), substituir(original, revisao3));
  await ler(revisao2, token, 404);
  const antesDaRevisao = (await ler(original, token)).fields;
  assert.equal(antesDaRevisao.substituido_por_id, undefined);

  await gravarLote(token, 200, novaVersao(revisao2, original, 2), substituir(original, revisao2));
  assert.deepEqual((await ler(original, token)).fields, {
    ...antesDaRevisao, substituido_por_id: texto(idCurto(revisao2)),
    versao_edicao: inteiro(versoes.get(original)),
  });
  assert.equal((await ler(revisao2, token)).fields.revisao_anterior_id.stringValue, idCurto(original));
  await remover(revisao2, token, 403);
  await gravarLote(token, 403, alterar(original, {}, ['substituido_por_id']));
  await gravarLote(token, 403, alterar(original, {status: texto('enviado')}));
  await gravarLote(token, 403, novaVersao(revisao3, original, 2), substituir(original, revisao3));
  await gravarLote(token, 403, novaVersao(revisao3, revisao2, 3), substituir(revisao2, revisao3));
  await gravarLote(token, 200, alterar(revisao2, {valor_total: inteiro(120)}));
  await gravarLote(token, 403, alterar(revisao2, {status: texto('enviado')}));
  await gravarLote(token, 200, alterar(revisao2, {status: texto('enviado'), emitido_em: agora}));
  await gravarLote(token, 200, novaVersao(revisao3, revisao2, 3), substituir(revisao2, revisao3));
  assert.equal((await ler(revisao3, token)).fields.revisao.integerValue, '3');

  const rascunhoLegado = `orcamentos/${id}-revisao-legada`;
  await gravarLote(token, 200, novaVersao(rascunhoLegado, legado, 2), substituir(legado, rascunhoLegado));
  for (const path of colecoes) {
    await ler(path.split('/')[0], token);
    for (const credencial of semAcesso) {
      await ler(path.split('/')[0], credencial, 403);
      await acessoNegado(path, credencial);
    }
  }
  for (const path of ['outras/' + id, 'clientes/' + id + '/privado/item']) {
    await acessoNegado(path, token);
    await ler(path.slice(0, path.lastIndexOf('/')), token, 403);
  }
} finally {
  await installRules(template);
}
const hash = createHash('sha256').update(bytes).digest('hex');
await writeFile(candidatePath + '.sha256', hash + '\n');
console.log('OK: autorização, histórico, revisões, vínculo ativo, versão e recibo de exclusão. SHA-256:', hash);
