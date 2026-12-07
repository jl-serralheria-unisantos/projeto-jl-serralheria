# JL Serralheria — Aplicativo de Orçamentos

**Projeto Curricular de Extensão (PCE) | Sistemas de Informação — Universidade Católica de Santos | 2026**

**Versão:** 1.0.0  
**Plataforma principal:** Android  
**Tecnologias:** Flutter, Dart e Firebase

## Sobre o projeto

O JL Serralheria foi desenvolvido para simplificar a elaboração e o gerenciamento de orçamentos de uma serralheria, atendendo às necessidades apresentadas pelo proprietário da empresa.

O aplicativo centraliza clientes, produtos e serviços, reduz a necessidade de cálculos manuais e permite gerar propostas comerciais em PDF para envio aos clientes.

A solução foi projetada para um único usuário autorizado, com foco em mobilidade, facilidade de uso, segurança e baixo custo operacional.

A proposta inicial de armazenamento local com SQLite evoluiu para uma arquitetura com persistência em nuvem utilizando Firebase e Cloud Firestore.

## Finalidade do repositório

Este repositório apresenta o resultado do Projeto Curricular de Extensão (PCE), desenvolvido pelos estudantes do curso de Sistemas de Informação da Universidade Católica de Santos, em parceria com a JL Serralheria.

O código-fonte está disponível publicamente como referência acadêmica e técnica para estudantes e desenvolvedores interessados na construção de aplicações móveis utilizando Flutter, Dart e Firebase.

O aplicativo foi desenvolvido para atender às necessidades específicas da JL Serralheria. O acesso ao ambiente de produção e aos dados comerciais da empresa é restrito ao proprietário autorizado.

## Objetivos

- Simplificar a elaboração de orçamentos.
- Reduzir erros em cálculos manuais.
- Centralizar informações de clientes, produtos e serviços.
- Facilitar a consulta de propostas comerciais.
- Preservar o histórico dos orçamentos.
- Permitir a geração e o compartilhamento de propostas em PDF.
- Disponibilizar uma solução móvel de fácil utilização e baixo custo operacional.

## Funcionalidades implementadas

| Módulo | Funcionalidades |
| --- | --- |
| Clientes | Cadastro, listagem, busca por nome ou telefone, edição, arquivamento e reativação. |
| Produtos | Cadastro, listagem, busca por código, nome ou categoria, edição de preços, desativação e reativação. |
| Serviços | Cadastro, listagem, busca, edição de valores, desativação e reativação. |
| Orçamentos | Seleção do cliente, inclusão de produtos, serviços e itens manuais, quantidades fracionárias, valores unitários, subtotais, descontos e validade. |
| Histórico | Consulta de propostas, alteração de status, edição de rascunhos e criação de revisões numeradas de propostas protegidas. |
| PDF | Geração, visualização e compartilhamento de orçamentos, preservando os dados registrados e a privacidade das observações internas. |
| Painel | Acesso aos módulos, propostas recentes e resumo financeiro das versões vigentes, com indicação de dados indisponíveis, desatualizados ou parciais. |
| Autenticação | Login por e-mail e senha, restrito à conta autorizada. |
| Segurança | Regras de acesso, proteção do histórico, controle de concorrência e prevenção de duplicidades em reenvios. |
| Usabilidade | Interface responsiva, buscas normalizadas, suporte a fontes ampliadas e carregamento independente dos módulos. |

Os cadastros são arquivados ou desativados em vez de excluídos fisicamente, preservando os vínculos com os orçamentos anteriores.

Apenas rascunhos de orçamento elegíveis podem ser excluídos, mantendo um recibo técnico da operação.

## Fluxo de utilização

1. Realizar a autenticação.
2. Cadastrar ou selecionar um cliente.
3. Consultar os produtos e serviços disponíveis.
4. Criar um novo orçamento.
5. Adicionar produtos, serviços ou itens manuais.
6. Informar quantidades, valores, descontos, validade e observações.
7. Conferir os cálculos realizados automaticamente.
8. Salvar o orçamento.
9. Gerar e compartilhar o PDF com o cliente.
10. Acompanhar o status e o histórico da proposta.

Os orçamentos podem apresentar os seguintes status:

- Em aberto.
- Enviado.
- Aprovado.
- Recusado.

## Tecnologias utilizadas

| Tecnologia | Aplicação |
| --- | --- |
| Flutter | Desenvolvimento das interfaces e dos componentes do aplicativo. |
| Dart | Implementação dos modelos, interfaces e regras de negócio. |
| Firebase Authentication | Autenticação e identificação da conta autorizada. |
| Cloud Firestore | Persistência dos dados, consultas, transações e regras de segurança. |
| pdf | Geração dos documentos de orçamento. |
| printing | Visualização, impressão e compartilhamento de PDFs. |
| intl | Formatação de valores monetários e datas. |
| crypto | Geração de identificadores de conteúdo por SHA-256. |
| web | Armazenamento de marcadores de operações na versão Web. |
| Flutter Test | Testes automatizados. |
| Firebase Emulator Suite | Validação das regras de segurança e testes de integração. |
| Git e GitHub | Controle de versões, colaboração e revisão de código. |

## Arquitetura do sistema

O aplicativo utiliza uma organização modular, separando interfaces, modelos de dados, repositórios e regras de negócio.

O estado da aplicação centraliza as informações necessárias às interfaces. Os repositórios são responsáveis pela comunicação com o Cloud Firestore, enquanto o Firebase Authentication controla a autenticação do proprietário.

O serviço de PDF utiliza os dados registrados nos orçamentos para gerar os documentos comerciais.

### Estrutura principal

```text
lib/
├── app.dart
├── app_state.dart
├── main.dart
├── firebase_options.dart
├── data/
│   ├── models/
│   ├── repositories/
│   └── operacoes/
├── features/
│   ├── auth/
│   ├── clientes/
│   ├── produtos/
│   ├── servicos/
│   ├── orcamentos/
│   └── pdf/
└── shared/

test/
integration_test/
scripts/
docs/
android/
```

### Banco de dados

O Cloud Firestore armazena os registros em quatro coleções principais:

```text
Cloud Firestore
├── clientes
├── produtos
├── servicos
└── orcamentos
```

Os documentos de orçamento armazenam os itens, valores, informações comerciais e dados históricos do cliente utilizados na proposta.

Essa estrutura permite preservar os registros mesmo quando informações do catálogo ou dos clientes são alteradas posteriormente.

## Segurança e integridade dos dados

A aplicação utiliza autenticação por e-mail e senha, associada ao UID da conta autorizada.

As regras do Firestore foram desenvolvidas para restringir o acesso aos dados e proteger a integridade das operações.

Entre os mecanismos implementados estão:

- Restrição de acesso ao usuário autorizado.
- Validação das operações de criação e edição.
- Preservação dos vínculos históricos.
- Proteção contra exclusões físicas indevidas.
- Controle de versões técnicas dos documentos.
- Controle de concorrência nas gravações.
- Prevenção de duplicidades em reenvios.
- Identificação e consulta de gravações pendentes.
- Validação da criação de revisões de orçamentos.

As regras disponíveis no repositório utilizam um template inicialmente fechado, sem o UID do proprietário.

A configuração do ambiente de produção deve permanecer restrita aos responsáveis autorizados.

## Como executar o projeto

### Utilização como referência acadêmica e técnica

Para executar ou estudar o aplicativo de forma independente, é necessário configurar um projeto próprio no Firebase.

O ambiente de produção da JL Serralheria não está disponível para utilização pública.

Credenciais de acesso, chaves privadas de assinatura e dados comerciais da empresa não são distribuídos pelo repositório.

A configuração de um ambiente independente não inclui os dados cadastrados pela serralheria.

### Pré-requisitos

- Git.
- Flutter SDK compatível com o projeto.
- Dart SDK compatível com a versão definida no `pubspec.yaml`.
- Google Chrome, para execução Web.
- Android SDK, para compilação e execução Android.
- JDK 17, para compilação Android.
- Firebase CLI e FlutterFire CLI, para configuração do Firebase.

Para executar os testes de integração com o Firebase Emulator Suite, também são necessários Node.js 22 e Java 21 ou superior.

### 1. Clonar o repositório

```bash
git clone https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria.git
cd projeto-jl-serralheria
```

### 2. Selecionar a versão consolidada

```bash
git checkout main
git pull
```

A branch `main` contém a versão consolidada do projeto.

### 3. Instalar as dependências

```bash
flutter pub get
```

### 4. Configurar um ambiente Firebase independente

1. Criar um projeto próprio no Firebase Console.
2. Habilitar o Firebase Authentication com o provedor de e-mail e senha.
3. Criar o banco de dados Cloud Firestore.
4. Configurar o aplicativo por meio do FlutterFire CLI.
5. Substituir as configurações originais do Firebase pelas configurações do novo projeto.
6. Criar uma conta de usuário autorizada.
7. Configurar o UID desse usuário.
8. Preparar, validar e publicar as regras de segurança exclusivamente no ambiente independente.

Para configurar o aplicativo:

```bash
dart pub global activate flutterfire_cli
firebase login
flutterfire configure
```

Durante a configuração, selecione exclusivamente o projeto Firebase criado para estudo ou desenvolvimento.

Confira se os arquivos de configuração correspondem ao novo ambiente:

```text
lib/firebase_options.dart
android/app/google-services.json
```

Não utilize o projeto Firebase de produção da JL Serralheria.

### 5. Configurar o usuário autorizado

Crie na raiz do projeto um arquivo chamado `.env.owner.json`:

```json
{
  "OWNER_UID": "UID_DO_USUARIO_AUTORIZADO"
}
```

Substitua o valor pelo UID da conta cadastrada no seu Firebase Authentication.

O arquivo identifica a conta autorizada. A senha é utilizada somente na tela de login.

Não inclua arquivos de configuração privada ou credenciais no Git.

### 6. Configurar as regras de segurança

Siga o procedimento da seção [Firebase](#firebase) para gerar e validar o candidato das regras com o UID configurado.

Publique somente o candidato validado no projeto Firebase independente.

### 7. Executar o aplicativo

Para executar em um dispositivo Android conectado ou emulador:

```bash
flutter run --dart-define-from-file=.env.owner.json
```

Para executar no navegador:

```bash
flutter run -d chrome --dart-define-from-file=.env.owner.json
```

A aplicação exige uma conta autorizada e conexão com os serviços Firebase.

## Firebase

### Configuração do proprietário

A configuração da conta autorizada deve ser realizada no projeto Firebase correspondente ao ambiente utilizado.

1. Habilite o provedor de e-mail e senha no Firebase Authentication.
2. Crie ou selecione a conta autorizada.
3. Copie o UID atribuído pelo Firebase.
4. Configure o arquivo local `.env.owner.json`.
5. Gere e valide o candidato das regras do Firestore.
6. Compile o aplicativo utilizando o mesmo UID.
7. Publique as regras validadas no ambiente autorizado.

Para impedir o cadastro direto de contas pela API, avalie a desativação da criação de contas por usuários finais em Authentication → Settings → User actions.

Caso essa opção exija Identity Platform, verifique sua disponibilidade e seus custos antes de habilitá-la. Enquanto o cadastro estiver aberto, as regras do Firestore continuam restringindo os dados à conta autorizada.

[Documentação de gerenciamento de usuários](https://docs.cloud.google.com/identity-platform/docs/concepts-manage-users).

O template `firestore.rules` do repositório deve permanecer com o UID vazio.

### Preparação e validação das regras

Os comandos abaixo utilizam Node.js 22, Java 21 ou superior e os emuladores locais.

```bash
node scripts/prepare-firestore.mjs .env.owner.json build/ativacao/candidato.rules
```

```bash
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-firestore.mjs build/ativacao/candidato.rules .env.owner.json"
```

O primeiro comando gera um candidato separado das regras.

O segundo valida o candidato, verifica sua correspondência com o UID configurado e executa a suíte de segurança no Firebase Emulator Suite.

Os testes abrangem autorização por UID, provedor e caminho, arquivamento, leitura de registros legados, imutabilidade do histórico e criação atômica de revisões.

Após a aprovação, o script registra o SHA-256 do candidato validado.

Na publicação manual, confirme o projeto, o banco e a conta autorizada. Publique exclusivamente o conteúdo do candidato aprovado.

O arquivo `firebase.json` da raiz aponta para o template inicialmente fechado. Não execute uma publicação direta desse template em produção.

A publicação das regras não exige migração dos documentos existentes.

Para recuperação de senha, redefina a senha da mesma conta, preservando o UID.

### Sessão e acesso offline

Ao iniciar ou retornar ao primeiro plano, o aplicativo verifica a sessão por meio do Firebase Authentication antes de liberar as telas privadas.

Caso não seja possível confirmar a sessão, o acesso permanece bloqueado e uma nova tentativa pode ser realizada.

A desativação ou exclusão da conta encerra o acesso quando a sessão é revalidada.

O encerramento da sessão descarta o estado privado em memória, mas não garante a exclusão física do cache do Firestore no dispositivo.

O aplicativo não foi projetado para operação integralmente offline. As gravações transacionais e a conferência para emissão de PDFs exigem conexão.

## Cálculo dos orçamentos

O cálculo financeiro utiliza representação decimal e arredondamento monetário por item.

Cada linha multiplica a quantidade pelo valor unitário. O resultado é arredondado para centavos antes da composição do subtotal.

O desconto é aplicado sobre a soma dos subtotais e não pode ser superior ao valor do orçamento.

### Exemplo de orçamento

| Item | Quantidade | Valor unitário | Subtotal |
| --- | ---: | ---: | ---: |
| Perfil de alumínio | 2 m | R$ 120,00 | R$ 240,00 |
| Instalação | 1 serviço | R$ 150,00 | R$ 150,00 |
| Acessório | 2 un. | R$ 15,00 | R$ 30,00 |
| Subtotal | | | R$ 420,00 |
| Desconto | | | R$ 20,00 |
| **Valor final** | | | **R$ 400,00** |

*Valores fictícios utilizados para demonstração.*

O editor aceita até nove dígitos inteiros, duas casas decimais para valores monetários e seis casas decimais para quantidades.

O subtotal máximo por orçamento é de R$ 999.999.999,99.

A unidade de medida é configurável nos cadastros.

Os registros históricos preservam seus valores originais. Quando são identificadas divergências entre os valores registrados e os cálculos, o aplicativo sinaliza a necessidade de revisão.

### Registros financeiros históricos

A leitura dos preços aceita números e representações monetárias históricas compatíveis.

Campos ausentes, ilegíveis ou inconsistentes são sinalizados para revisão.

O orçamento compara os totais em centavos e apresenta confirmação quando uma edição modifica o valor histórico.

O painel considera as propostas vigentes não recusadas e sinaliza registros que precisam de revisão.

O resumo financeiro permanece indisponível até a primeira leitura completa da coleção. Caso uma recarga posterior falhe, o valor conhecido é identificado como desatualizado.

Registros históricos inconsistentes permanecem acessíveis para consulta em **A revisar**, sem integrar os totais confirmados nem permitir a emissão de PDFs incorretos.

## Histórico e revisões

Cada orçamento mantém os dados comerciais utilizados no momento da sua criação, incluindo informações do cliente, produtos, serviços e valores.

Os dados do cliente são registrados no campo `cliente_snapshot`.

Dessa forma, alterações posteriores nos cadastros não modificam automaticamente as informações das propostas históricas.

Rascunhos podem ser editados diretamente.

Quando uma proposta protegida é alterada, o sistema cria uma nova revisão numerada e preserva a versão anterior.

As regras de segurança exigem que a nova revisão e o vínculo com a versão substituída sejam gravados na mesma operação.

O proprietário pode consultar as versões anteriores e gerar o PDF correspondente à versão selecionada.

Orçamentos antigos sem snapshot são tratados como versões potencialmente emitidas. A aplicação identifica quando os dados originais do cliente ou as datas históricas não foram registrados.

Os clientes arquivados e os produtos ou serviços desativados permanecem vinculados aos registros anteriores.

## Geração de PDF

O aplicativo permite gerar, visualizar e compartilhar documentos comerciais em PDF.

O documento apresenta as informações registradas na proposta, incluindo:

- Identificação da serralheria.
- Dados do cliente.
- Data do orçamento.
- Produtos e serviços.
- Quantidades e unidades.
- Valores unitários.
- Subtotais.
- Descontos.
- Valor final.
- Validade.
- Observações destinadas ao cliente.

### Privacidade das informações

As observações internas dos cadastros e dos orçamentos permanecem restritas ao aplicativo.

Somente as informações inseridas nos campos destinados ao cliente são incluídas no documento compartilhado.

Antes de disponibilizar o PDF, a aplicação confere o conteúdo comercial com os dados registrados no servidor.

Caso haja divergências, os dados atualizados são apresentados para nova conferência.

O PDF utiliza as fontes Noto Sans Regular e Bold incorporadas aos arquivos locais do projeto.

As fontes foram obtidas do [projeto Noto](https://github.com/notofonts/noto-fonts/tree/main/hinted/ttf/NotoSans) e são acompanhadas pela licença SIL Open Font License 1.1, disponível em `assets/fonts/OFL-NotoSans.txt`.

## Confiabilidade das gravações

Os formulários preservam as informações digitadas enquanto aguardam a confirmação das operações.

Cada criação recebe um identificador que pode ser reutilizado em tentativas de gravação da mesma operação.

O sistema utiliza identificadores técnicos e marcadores persistentes para conferir gravações interrompidas e evitar duplicidades em reenvios.

A identidade da criação utiliza SHA-256 sobre uma representação determinística do conteúdo original, do identificador e do tipo da operação.

O hash funciona como impressão digital do conteúdo e não substitui mecanismos de criptografia.

A funcionalidade **Gravações pendentes** permite consultar o servidor para verificar operações cujo resultado não pôde ser confirmado.

Quando o servidor identifica um conflito de edição, o aplicativo preserva as informações digitadas e solicita a conferência da versão atual.

As versões técnicas dos documentos são independentes das revisões comerciais dos orçamentos.

A exclusão de um rascunho elegível mantém um recibo técnico mínimo para impedir que uma tentativa atrasada recrie o documento excluído.

A reinstalação do aplicativo ou a limpeza do armazenamento local pode remover os marcadores de operações pendentes. Os campos dos formulários são mantidos em memória durante a edição.

## Testes e validações

O projeto possui testes automatizados das regras financeiras, dos componentes da interface, da autenticação e da integração com o Firebase.

### Resultados registrados na versão 1.0.0

| Verificação | Resultado |
| --- | --- |
| Testes Flutter | 121 testes aprovados |
| Análise estática | Sem problemas identificados |
| Regras de segurança | Validadas no Firebase Emulator Suite |
| Integração Web | 24 cenários aprovados no Chrome com dados fictícios |
| Responsividade | Validada em diferentes tamanhos de tela e escalas de texto |
| Build Web | Concluído |
| Build Android debug | Concluído |
| Build Android release | Concluído |
| Assinatura do APK release | Verificada |

Os testes abrangem cálculos financeiros, autenticação, histórico, revisões, concorrência, idempotência, privacidade dos PDFs e usabilidade.

As evidências das validações estão registradas nos Pull Requests:

- [PR #14 — Usabilidade e desempenho](https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria/pull/14)
- [PR #15 — Preparação da entrega Android](https://github.com/jl-serralheria-unisantos/projeto-jl-serralheria/pull/15)

### Executar os testes automatizados

```bash
flutter analyze
flutter test
```

### Testar as regras com configuração fictícia

```bash
node scripts/prepare-firestore.mjs scripts/emulator-owner.json build/teste/candidato.rules
```

```bash
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-firestore.mjs build/teste/candidato.rules scripts/emulator-owner.json"
```

### Testar a integração Web

```bash
flutter build web --release --no-web-resources-cdn --target integration_test/concorrencia_web.dart --output build/teste/web-concorrencia
```

```bash
npx --yes firebase-tools@14.27.0 emulators:exec --only "auth,firestore" --project demo-jl-serralheria "node scripts/test-concorrencia-web.mjs build/teste/candidato.rules build/teste/web-concorrencia"
```

Os testes utilizam um ambiente fictício e independente dos dados comerciais da serralheria.

Em ambientes com outro caminho para o Chrome, configure a variável `CHROME_PATH`.

### Validação dos documentos PDF

Para conferir a extração de texto e a renderização de amostras sintéticas, instale as bibliotecas `pypdfium2` e `Pillow` em um ambiente Python local.

No PowerShell:

```powershell
$env:PDF_QA_DIR = 'build/pdf-qa/samples'
flutter test test/pdf_privacidade_test.dart
python scripts/check-pdf-fixtures.py build/pdf-qa/samples
```

### Critérios de teste manual

- Autenticar com a conta autorizada.
- Verificar o carregamento dos módulos.
- Cadastrar, editar, pesquisar, arquivar e reativar clientes.
- Cadastrar, editar, pesquisar, desativar e reativar produtos e serviços.
- Criar orçamentos com produtos, serviços e itens manuais.
- Conferir quantidades, valores, descontos e totais.
- Salvar e consultar propostas.
- Alterar o status dos orçamentos.
- Visualizar e compartilhar PDFs.
- Conferir a privacidade das observações internas.
- Editar uma proposta protegida e verificar a criação de uma revisão.
- Verificar o comportamento em falhas de carregamento.

Utilize exclusivamente dados fictícios em um ambiente autorizado de testes.

## Geração e distribuição do APK

A versão Android foi preparada para distribuição manual por meio de APK, sem necessidade de publicação na Google Play.

**Versão:** 1.0.0  
**Compatibilidade mínima:** Android 7.0 (API 24)

A compilação release exige uma chave de assinatura válida.

Para instruções de assinatura, compilação, instalação e atualização do aplicativo, consulte:

[Guia de entrega Android](docs/entrega-android.md).

As futuras atualizações devem preservar o identificador do pacote, utilizar a mesma chave de assinatura e incrementar o código da versão.

As chaves privadas de assinatura e suas senhas não fazem parte do repositório.

## Controle de versões

O projeto utiliza Git e GitHub para organização das atividades e integração do código.

### Branches principais

- `main`: versão consolidada do projeto.
- `develop`: branch de integração.
- `feature/*`: desenvolvimento de funcionalidades.
- `fix/*`: correções e melhorias.
- `release/*`: preparação de versões para entrega.

### Fluxo de desenvolvimento

```bash
git checkout develop
git pull
git checkout -b feature/nome-da-tarefa
```

Antes de abrir um Pull Request:

```bash
flutter analyze
flutter test
git diff --check
```

Após a validação, registre as alterações e abra um Pull Request para a branch `develop`.

A versão consolidada deve ser integrada à `main` após revisão.

Não inclua senhas, arquivos privados, chaves de assinatura ou dados comerciais nos commits.

## Situação da entrega

A versão 1.0.0 contempla as funcionalidades centrais descritas na documentação final do PCE, correspondente à segunda entrega do projeto.

O desenvolvimento das funcionalidades previstas foi concluído e o código consolidado está disponível na branch `main`.

As regras de segurança atualizadas foram validadas no ambiente de testes e publicadas no ambiente de produção, conforme os registros da equipe.

Foi gerado um APK release assinado para homologação utilizando a conta de teste.

A instalação definitiva, a configuração da conta do proprietário, a custódia recuperável da chave de assinatura e a homologação no dispositivo físico permanecem como atividades de entrega operacional.

## Melhorias futuras

As seguintes propostas foram identificadas como possibilidades de evolução do projeto, não fazendo parte do escopo funcional obrigatório da entrega atual:

- Atualização e ampliação do catálogo de produtos.
- Implementação de cópias de segurança independentes e exportação de dados.
- Relatórios comerciais por período e situação.
- Personalização dos modelos de PDF.
- Aprimoramento do registro de materiais e medidas.
- Automação adicional de cálculos por medida e peso, após validação das regras com o proprietário.

As melhorias devem ser avaliadas conforme sua utilidade, complexidade e custo operacional.

## Equipe de desenvolvimento

- Gabriel Nascimento Fujii
- Breno Oliveira Severino
- Felipe Garrido Serra Shinzato
- Daniel Thalys Fagundes Oliveira
- João Vitor Teodoro do Nascimento
- João Victor Gonçalves Correia Evangelista

**Instituição:** Universidade Católica de Santos (UNISANTOS)

**Centro:** Ciências Exatas, Arquitetura e Engenharias

**Curso:** Sistemas de Informação

**Disciplina:** Programação para Ambientes Distribuídos — PCE

**Professora:** Me. Roseli Fernandes Rocha

**Ano:** 2026

## Referências técnicas

- [Documentação oficial do Flutter](https://docs.flutter.dev/)
- [Documentação oficial do Dart](https://dart.dev/)
- [Cloud Firestore](https://firebase.google.com/docs/firestore?hl=pt-br)
- [Firebase Authentication](https://firebase.google.com/docs/auth?hl=pt-br)
- [Firebase Emulator Suite](https://firebase.google.com/docs/emulator-suite)
- [Documentação do GitHub](https://docs.github.com/)

---

Projeto acadêmico desenvolvido em parceria com a JL Serralheria, com o objetivo de aplicar conhecimentos de desenvolvimento de software na solução de uma necessidade real da comunidade.
