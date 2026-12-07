# JL Serralheria — Aplicativo de orçamentos

**Projeto Curricular de Extensão (PCE) | Sistemas de Informação — Universidade Católica de Santos | 2026**

Versão **1.0.0** — código consolidado para a entrega acadêmica; APK release assinado para homologação.

O JL Serralheria foi desenvolvido para simplificar a elaboração e o gerenciamento de orçamentos de uma serralheria. O aplicativo centraliza clientes, produtos e serviços, reduz a necessidade de cálculos manuais e permite gerar propostas em PDF para envio aos clientes.

A solução foi projetada para um único usuário autorizado, com foco em mobilidade, facilidade de uso e baixo custo operacional. A proposta inicial de armazenamento local com SQLite evoluiu para a persistência em nuvem com Cloud Firestore.

## Funcionalidades implementadas

| Módulo | Funcionalidades |
| --- | --- |
| Clientes | Cadastro, listagem, busca por nome ou telefone, edição, arquivamento e reativação. O histórico dos orçamentos permanece preservado. |
| Produtos | Cadastro, listagem, busca por código, nome ou categoria, edição de preços e demais dados, desativação e reativação. |
| Serviços | Cadastro, listagem, busca, edição de valores e demais dados, desativação e reativação. |
| Orçamentos | Seleção explícita do cliente, inclusão de produtos, serviços e itens manuais, quantidades fracionárias, valores unitários, subtotais, desconto, validade e valor final. |
| Histórico | Consulta de propostas, alteração de status (Em aberto, Enviado, Aprovado ou Recusado), edição de rascunhos e criação de revisões numeradas de propostas protegidas. |
| PDF | Geração, visualização e compartilhamento da versão selecionada, preservando os dados registrados e separando observações internas das informações destinadas ao cliente. |
| Painel | Acesso aos módulos, propostas recentes e resumo financeiro das versões vigentes não recusadas, com indicação de dados indisponíveis, desatualizados ou parciais. |
| Segurança e confiabilidade | Login por e-mail e senha restrito ao proprietário autorizado, regras de acesso, controle de conflitos de edição e consulta de gravações pendentes para prevenir duplicidades em reenvios. |
| Usabilidade | Layout adaptável a telas menores, fontes ampliadas, buscas normalizadas e carregamento independente das coleções. |

Os cadastros são arquivados ou desativados em vez de excluídos fisicamente, para preservar os vínculos históricos. Apenas rascunhos de orçamento elegíveis podem ser excluídos, mantendo um recibo técnico da operação.

## Tecnologias utilizadas

- **Flutter e Dart:** interfaces, modelos e regras de negócio.
- **Firebase Authentication:** identificação da conta autorizada.
- **Cloud Firestore:** persistência de clientes, produtos, serviços e orçamentos; consultas, transações e regras de segurança.
- **pdf e printing:** geração, visualização e compartilhamento de propostas.
- **intl:** formatação de datas e valores monetários.
- **crypto e web:** identificação de conteúdo por SHA-256 e marcadores de operações na versão Web.
- **Flutter Test e Firebase Emulator Suite:** testes automatizados e de integração.
- **Git e GitHub:** controle de versões e colaboração.

## Estrutura principal

```text
lib/
  app.dart
  app_state.dart
  main.dart
  firebase_options.dart

  data/
    models/
    repositories/

  features/
    clientes/
    produtos/
    servicos/
    orcamentos/
    pdf/

  shared/
    formatters.dart
```

## Como executar o projeto

Clone o repositório:

```bash
git clone https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria.git
cd projeto-jl-serralheria
```

A branch padrão `main` contém a versão consolidada para avaliação. Para contribuir com o desenvolvimento, utilize `develop` e siga o fluxo de branches descrito abaixo.

```bash
git checkout main
git pull
```

Instale as dependências:

```bash
flutter pub get
```

Antes de executar, configure o arquivo local `.env.owner.json` conforme a seção [Firebase](#firebase). A aplicação exige uma conta autorizada e conexão com os serviços Firebase; o acesso ao código-fonte público não concede acesso aos dados da serralheria.

```bash
flutter run --dart-define-from-file=.env.owner.json
```

Para executar no Chrome, utilize `flutter run -d chrome --dart-define-from-file=.env.owner.json`. Para a avaliação, utilize a demonstração com dados fictícios ou os testes isolados descritos abaixo. Não compartilhe senhas, arquivos de assinatura ou dados de clientes reais.

## Firebase

### Configuração do proprietário

1. No projeto correto do Firebase, habilite o provedor **E-mail/senha** em Authentication. Em **Users**, crie a conta do proprietário pelo console ou selecione a conta existente. Copie o UID atribuído pelo Firebase. Use as credenciais apenas no login.
2. Para impedir cadastro direto pela API, desative a criação de contas pelos usuários finais em **Authentication → Settings → User actions**. Caso essa opção exija Identity Platform no seu projeto, verifique disponibilidade e custo antes de habilitá-la. Enquanto o cadastro no provedor estiver aberto, outras contas poderão existir no Auth, mas as regras abaixo bloqueiam o acesso delas aos dados. [Documentação de cadastro pelo administrador](https://docs.cloud.google.com/identity-platform/docs/concepts-manage-users)
3. Crie `.env.owner.json` com o conteúdo `{"OWNER_UID":"UID_COPIADO_DO_CONSOLE"}` usando o UID real. Este arquivo identifica a conta. A senha pertence ao login. Use o mesmo JSON na validação e em `flutter run`, `flutter build web` e `flutter build apk` com `--dart-define-from-file=.env.owner.json`. O template `firestore.rules` do repositório deve permanecer com UID vazio.
4. Prepare o candidato em um caminho novo. Os comandos abaixo usam Node.js 22, Java 21 ou superior e somente os emuladores locais. O provisionamento das contas de teste ocorre no projeto fictício `demo-jl-serralheria`.

```sh
node scripts/prepare-firestore.mjs .env.owner.json build/ativacao/candidato.rules
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-firestore.mjs build/ativacao/candidato.rules .env.owner.json"
```

O primeiro comando gera um arquivo separado. O segundo lê o candidato sem modificá-lo, verifica o UID contra o JSON do build e carrega o conteúdo no emulador. A suíte cobre autorização por UID, provedor e caminho, arquivamento, leitura de legados, imutabilidade do histórico e a criação atômica de revisões. Somente após aprovação ela imprime o SHA-256 e grava `candidato.rules.sha256`. Arquive o candidato, o hash e a identificação do build juntos. Repita a validação após qualquer alteração.

Na ativação manual, confira projeto, banco e conta no console, a sincronização das últimas alterações e a assinatura do APK. Instale a versão atual antes de liberar o uso após a atualização das regras. No projeto correto, abra **Firestore Database → Rules**, carregue o conteúdo **do candidato aprovado com o UID real** e publique manualmente. O `firebase.json` da raiz aponta ao template fechado. Compare o SHA-256 dos bytes UTF-8 do ruleset publicado com o registro da validação e confirme a leitura com a conta do proprietário. A transição preserva os documentos e dispensa migração. Para recuperação de senha, redefina a senha da mesma conta para preservar o UID.

### Sessão e acesso offline

Ao iniciar ou voltar ao primeiro plano, o aplicativo consulta o Firebase Authentication antes de mostrar dados. Enquanto verifica a conta, bloqueia as telas privadas. Falha de conexão mantém a sessão bloqueada e oferece nova tentativa. Uma validação bem-sucedida permite continuar a edição aberta. Desativação, exclusão ou credencial de sessão inválida encerram o acesso e descartam o estado privado em memória. O logout não garante exclusão física do cache do Firestore no aparelho. Uma desativação administrativa durante o uso contínuo pode ser percebida na próxima revalidação. O aplicativo não faz consultas periódicas de autenticação.

### Testar com a configuração fictícia

Para desenvolvimento, use o JSON de demonstração exclusivamente com os emuladores. Em um diretório de saída novo, execute:

```sh
node scripts/prepare-firestore.mjs scripts/emulator-owner.json build/teste/candidato.rules
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-firestore.mjs build/teste/candidato.rules scripts/emulator-owner.json"
flutter analyze
flutter test
```

Depois da suíte das regras, compile e execute a integração com o SDK real no Chrome. O script confere o mesmo SHA-256 e abre duas abas de uma mesma origem em um perfil isolado. Em ambientes com outro caminho para o Chrome, defina `CHROME_PATH`.

```sh
flutter build web --release --no-web-resources-cdn --target integration_test/concorrencia_web.dart --output build/teste/web-concorrencia
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-concorrencia-web.mjs build/teste/candidato.rules build/teste/web-concorrencia"
```

O projeto utiliza Firebase e Cloud Firestore como persistência principal dos dados.

Antes de executar o aplicativo, confirme se os arquivos de configuração do Firebase estão corretamente presentes no projeto, como:

```text
lib/firebase_options.dart
android/app/google-services.json
```

Caso o projeto seja clonado em uma nova máquina e haja erro de Firebase, verifique a configuração pelo Firebase CLI ou pelo FlutterFire CLI.

## Fluxo de branches

Branches principais:

- `main`: versão final e estável
- `develop`: branch de integração
- `feature/*`: branches de desenvolvimento de funcionalidades

Exemplos:

```text
feature/clientes
feature/produtos-servicos
feature/orcamentos
feature/pdf-documentacao
feature/pdf-orcamento
```

## Como iniciar uma tarefa

Antes de começar qualquer tarefa:

```bash
git checkout develop
git pull
git checkout -b feature/nome-da-tarefa
```

Exemplo:

```bash
git checkout develop
git pull
git checkout -b feature/pdf-orcamento
```

## Antes de abrir Pull Request

Execute:

```bash
flutter analyze
flutter test
```

Depois faça commit e push:

```bash
git add .
git commit -m "Descreve a alteração realizada"
git push -u origin feature/nome-da-tarefa
```

O Pull Request deve ser aberto para:

```text
feature/nome-da-tarefa -> develop
```

## Critérios de teste manual

Utilize dados fictícios em ambiente autorizado de testes:

- Entrar com a conta autorizada e verificar o carregamento dos módulos.
- Cadastrar, editar, pesquisar, arquivar e reativar clientes.
- Cadastrar, editar, pesquisar, desativar e reativar produtos e serviços.
- Criar orçamento, selecionar explicitamente o cliente e adicionar produtos, serviços e itens manuais.
- Conferir quantidades, valores unitários, subtotais, desconto, validade e total.
- Salvar, consultar detalhes e alterar o status do orçamento.
- Visualizar e compartilhar o PDF, conferindo que as observações internas não são incluídas.
- Editar uma proposta protegida e conferir a nova revisão e a preservação do histórico.
- Verificar a indicação de dados indisponíveis ou desatualizados em caso de falha de carregamento.

## Geração de APK para Android

Consulte o [guia de entrega Android v1.0.0](docs/entrega-android.md) para configurar a assinatura release, compilar com a conta correta, verificar o APK e instalar ou atualizar o aplicativo.

## Situação da entrega v1.0.0

A versão consolidada contempla as funcionalidades centrais descritas na documentação final do PCE (2ª entrega). O código da entrega acadêmica foi integrado à branch `main`.

### Validações registradas pela equipe

| Verificação | Resultado registrado |
| --- | --- |
| Testes Flutter | 121 testes aprovados |
| Análise estática | `flutter analyze` sem problemas |
| Regras de segurança | Validadas no Firebase Emulator Suite |
| Integração Web | 24 cenários aprovados no Chrome com o SDK real e dados fictícios |
| Compilação | Web release, Android debug e APK Android release assinado |
| APK de homologação | Versão 1.0.0, Android 7.0 (API 24) ou superior |

Evidências: [PR #14 — usabilidade e desempenho](https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria/pull/14) e [PR #15 — preparação da entrega Android](https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria/pull/15).

As regras de segurança atualizadas foram publicadas no ambiente de produção com a conta de teste, conforme o registro da equipe. Permanecem pendentes a instalação e a homologação definitiva no dispositivo do proprietário, a configuração da conta definitiva e a custódia recuperável da chave de assinatura. O APK preparado utiliza a conta de teste; não contém a chave privada de assinatura nem a senha da conta.

A distribuição prevista é manual por APK, sem publicação na Google Play.

### Melhorias futuras (fora do escopo desta entrega)

- Atualização e ampliação do catálogo conforme as necessidades do proprietário.
- Cópias de segurança independentes e exportação dos dados.
- Relatórios comerciais por período e situação.
- Personalização do modelo de PDF.
- Registro de materiais e medidas, com eventual automação de cálculos após validação das regras com o proprietário.

## Cálculo dos orçamentos

### Conteúdo compartilhado no PDF

O PDF inclui o nome, o telefone e o endereço do cliente. As observações dos cadastros e as **Observações internas** do orçamento ficam no aplicativo. Use **Observações para o cliente** no orçamento e **Detalhes para o cliente** em cada item para publicar texto. Nos registros históricos, ambos os campos públicos começam vazios. No formulário do orçamento, **Copiar para observações do cliente** acrescenta a nota interna ao texto público para revisão antes de salvar. Ao trocar a origem ou o tipo de um item com detalhes preenchidos, o formulário pede confirmação antes de limpar o campo.

O PDF incorpora Noto Sans Regular e Bold a partir dos assets locais. Os arquivos originais foram obtidos do [projeto Noto](https://github.com/notofonts/noto-fonts/tree/main/hinted/ttf/NotoSans) e a licença SIL Open Font License 1.1 acompanha as fontes em `assets/fonts/OFL-NotoSans.txt`.

A cobertura inclui os caracteres brasileiros e os símbolos comerciais testados. Alguns alfabetos e emojis podem aparecer como glifos ausentes.

Para conferir a extração de texto e renderizar as amostras sintéticas, instale `pypdfium2` e `Pillow` em um ambiente Python local e execute no PowerShell:

```powershell
$env:PDF_QA_DIR = 'build/pdf-qa/samples'
flutter test test/pdf_privacidade_test.dart
python scripts/check-pdf-fixtures.py build/pdf-qa/samples
```

### Gravações pendentes nos cadastros

Os formulários mantêm os campos preenchidos enquanto aguardam uma confirmação. Nos cadastros, **Sair e aguardar** pode fechar o diálogo com a gravação em andamento. Se a confirmação demorar, o aplicativo informa que o resultado ainda é desconhecido. Gravações transacionais precisam de conexão. A interface atualiza os dados após confirmação do servidor.

Cada criação recebe um ID que vale para todas as suas tentativas. Antes de chamar o Firestore, cada tentativa grava uma chave imutável própria contendo apenas identificadores técnicos, o tipo e a identidade da criação, separados por projeto Firebase e usuário. Consultas com resultado incerto deixam essas chaves intactas. Um desfecho confirmado no servidor permite limpar os marcadores da mesma identidade. Uma rejeição restrita ao envio atual limpa apenas a chave desse envio.

A identidade da criação usa SHA-256 sobre uma representação versionada e determinística do conteúdo original, do ID e do tipo. A revisão inclui o ID do predecessor e conserva a data escolhida no primeiro envio. Edições posteriores preservam a identidade inicial. As regras verificam o formato e a imutabilidade do campo. O hash é uma impressão digital, sem garantia de sigilo para dados previsíveis. Registros legados continuam legíveis e editáveis, mas uma criação com identidade ausente exige conferência em caso de reenvio.

**Gravações pendentes** consulta o servidor ao iniciar a sessão autorizada e após a reconexão. A consulta distingue documento existente, documento excluído após a criação e conflito de identidade. Quando o servidor ainda não tem o registro, a pendência continua disponível. Os campos do formulário ficam em memória, permitindo o mesmo reenvio enquanto o formulário está aberto. A reinstalação e a limpeza do armazenamento podem remover a lista de pendências. Formulários iniciados independentemente em outro dispositivo recebem IDs próprios.

Uma edição usa a versão técnica capturada ao abrir o formulário. Se o servidor indicar conflito, o editor de orçamento mantém o texto digitado e solicita conferência da versão atual antes de liberar outra tentativa. A versão técnica é independente da revisão comercial. Registros antigos começam na versão técnica zero e recebem o campo ao gravar. Excluir um rascunho remove o conteúdo da proposta e deixa um recibo técnico mínimo no mesmo ID para impedir que uma tentativa atrasada o recrie. O aplicativo omite o recibo das listas e detalhes.

As transações acrescentam uma leitura pontual por criação ou edição de cadastro. A criação de orçamento lê também o cliente, e uma revisão lê o documento anterior. Consultar pendências acrescenta uma leitura por ID consultado. A gravação de uma revisão continua usando duas escritas. O recibo de rascunho conta como documento armazenado e pode ser lido nas consultas da coleção.

### Histórico, revisões e arquivamento

Cada novo orçamento guarda em `cliente_snapshot` o nome, o telefone e o endereço usados na proposta. O PDF lê esse snapshot e os itens e valores já armazenados no orçamento. Alterações posteriores no cadastro ou no catálogo ficam fora da versão registrada. Na edição, o proprietário pode selecionar outro cliente ou escolher explicitamente os dados atuais do cliente original.

Visualizar ou compartilhar um PDF exige conexão. A transação compara a versão exibida com o conteúdo comercial salvo e registra a primeira tentativa de emissão antes de abrir a ação do sistema, inclusive com status **Em aberto**. Se houver divergência, os dados atualizados são exibidos e o proprietário precisa solicitar o PDF novamente. Alterar o status para **Enviado**, **Aprovado** ou **Recusado** também protege a versão. Uma ação cancelada depois da gravação continua protegida.

Rascunhos com snapshot podem ser editados no mesmo documento. Ao salvar alterações de uma versão protegida, o aplicativo cria uma revisão numerada, com ID próprio, nova data e status **Em aberto**. As regras exigem que a nova revisão e o vínculo recíproco com a versão substituída sejam gravados na mesma operação. Os botões no detalhe permitem navegar pelas versões e gerar o PDF da versão selecionada. O painel conta somente a versão vigente de cada cadeia válida e sinaliza **Total parcial** se houver valores ou vínculos pendentes de revisão. As versões inconsistentes ficam acessíveis na lista para consulta. As regras protegem o histórico contra alterações comerciais e exclusões físicas pelos clientes.

Orçamentos antigos sem snapshot são tratados como versões potencialmente emitidas, inclusive quando estão em aberto. A tela e o PDF informam que os dados originais do cliente não foram registrados. Datas ausentes ou ilegíveis também aparecem como não registradas. A primeira revisão criada a partir de um legado pode usar o cadastro disponível no momento da edição. O documento anterior continua sem snapshot.

Clientes podem ser arquivados e reativados na tela de cadastro. O Firestore confirma se o cliente está ativo para novas propostas e trocas de cliente. Quando um novo snapshot é necessário, o contato conferido deve corresponder ao contato atual do servidor. O orçamento mantém seu vínculo e snapshot histórico ao editar ou revisar uma proposta para o mesmo cliente arquivado. Produtos e serviços desativados continuam no catálogo e nos itens históricos.

### Política financeira

Cada linha multiplica a quantidade pelo preço unitário em representação decimal exata e arredonda uma vez para centavos. Meio centavo arredonda para cima. O subtotal soma os centavos das linhas. O desconto pode ir de zero até o subtotal, inclusive. Por exemplo, 200 linhas de 0,125 m a R$ 1,00/m somam R$ 26,00. Uma única linha de 25 m ao mesmo preço soma R$ 25,00.

O editor aceita até nove dígitos inteiros, duas casas para dinheiro e seis para quantidades positivas de qualquer unidade, inclusive metro, área e hora. A unidade é texto livre no cadastro. A vírgula separa decimais. O agrupamento de milhares exige uma parte decimal explícita, como em `1.234,56`. Para mil unidades inteiras, digite `1000`. O subtotal máximo por orçamento é R$ 999.999.999,99.

O Firestore mantém os campos numéricos existentes. A consulta usa o total gravado. Na falta dele, o leitor conserva o cálculo histórico. Se as linhas e o desconto não conciliam com o total gravado, o aplicativo solicita revisão antes de emitir um novo PDF e confirmação ao salvar a edição. Para registros sem itens, o PDF identifica o histórico e apresenta o total registrado. Atualizações de status continuam independentes. A adoção dessa regra dispensa migração em lote.

### Registros financeiros históricos

A leitura de preços de produtos e serviços aceita números e valores históricos como `R$ 125,50`. Zero é um preço válido. Um campo ausente ou ilegível fica pendente de revisão e o editor exige um preço válido antes de salvar. Uma string monetária sem símbolo e com separador ambíguo, como `0.125`, também exige revisão. Essa compatibilidade é exclusiva da leitura dos documentos.

O orçamento compara os totais em centavos. Por exemplo, um total gravado como `0.30000000000000004` equivale a R$ 0,30 para emissão e edição. Uma alteração de observações conserva o total bruto equivalente. Quando uma edição muda o total em centavos, ou quando o orçamento já exige revisão, o editor apresenta os dois valores antes da gravação. Cancelar mantém o documento original.

O painel e a lista somam os valores conhecidos das propostas vigentes não recusadas e sinalizam registros que precisam de revisão. O resumo permanece indisponível até a primeira leitura completa da coleção. Se uma recarga posterior falhar, o valor conhecido é identificado como desatualizado. Registros históricos inconsistentes ficam disponíveis para consulta em **A revisar**, sem integrar os totais confirmados nem permitir a emissão de PDFs incorretos. Um total ausente só pode ser reconstruído se houver itens com valores para o cálculo histórico. Um total explicitamente ilegível permanece pendente, mesmo quando há itens.
