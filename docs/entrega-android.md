# Entrega Android do JL Serralheria

A versão inicial é `1.0.0+1` no `pubspec.yaml`, com `versionName` 1.0.0 e `versionCode` 1. O Android exibe **JL Serralheria** e o APK exige Android 7.0 (API 24) ou superior. O identificador `com.example.projeto_jl_serralheria` corresponde ao cadastro Android do projeto Firebase `jl-serralheria-unisantos`. Alterar esse identificador exige avaliar o cadastro no Firebase e a continuidade das instalações existentes.

## Custódia da assinatura

Use o mesmo keystore PKCS#12 e o mesmo alias da v1.0.0 em todas as atualizações. Guarde uma cópia criptografada em local separado e a senha em um gerenciador de senhas sob custódia do responsável pela entrega. Antes de distribuir, teste a abertura dessa cópia e compare a impressão digital SHA-256 do certificado com a do APK. Se a chave for perdida, as instalações existentes deixam de receber atualizações assinadas por ela. [Assinatura de aplicativos Android](https://developer.android.com/studio/publish/app-signing)

Para criar a primeira chave em um ambiente novo, execute o comando abaixo apenas se a instalação ainda puder começar com uma chave nova. Para esta entrega, use a chave já criada. O `keytool` solicita a senha pelo terminal. Mantenha o PKCS#12 e os arquivos de credenciais fora do repositório. [Compilação Android com Flutter](https://docs.flutter.dev/deployment/android)

```powershell
keytool -genkeypair -storetype PKCS12 -keystore 'D:\LocalPrivado\jl-serralheria-release.p12' -alias jl-serralheria -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=JL Serralheria'
```

Na máquina de preparação, a senha inicial foi protegida com DPAPI e pode ser lida pelo mesmo usuário Windows na mesma máquina. Para criar uma cópia recuperável em outra máquina, use `keytool -importkeystore` para copiar o mesmo alias para um novo PKCS#12 em mídia criptografada. Guarde a senha de destino no gerenciador. Execute o bloco abaixo dentro do `try` da seção de compilação, depois de carregar a senha original no ambiente e no lugar do comando `flutter build`.

```powershell
$senhaCopia = Read-Host 'Senha da cópia' -AsSecureString
$ptrCopia = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($senhaCopia)
try {
    $env:JL_ANDROID_BACKUP_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptrCopia)
    keytool -importkeystore -srckeystore $env:JL_ANDROID_KEYSTORE -srcstoretype PKCS12 -srcalias jl-serralheria -srcstorepass:env JL_ANDROID_KEYSTORE_PASSWORD -destkeystore 'E:\CopiaCriptografada\jl-serralheria-release.p12' -deststoretype PKCS12 -deststorepass:env JL_ANDROID_BACKUP_PASSWORD -destkeypass:env JL_ANDROID_BACKUP_PASSWORD
    if ($LASTEXITCODE) { throw 'Falha ao copiar o keystore.' }
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptrCopia)
    Remove-Item Env:JL_ANDROID_BACKUP_PASSWORD -ErrorAction SilentlyContinue
}
```

Verifique a cópia com `keytool -list -v -storetype PKCS12 -keystore <cópia>` e compare o SHA-256 do certificado. Confirme que é possível assinar um APK com a cópia antes de depender dela para uma atualização.

## Compilar e conferir

Use o Flutter do projeto e configure o Gradle com JDK 17. A assinatura release lê o caminho absoluto do keystore, o alias e a senha das variáveis de ambiente abaixo. O arquivo `.env.owner.json` deve conter somente o `OWNER_UID` da conta escolhida para o build. E-mail e senha da conta Firebase são usados no login.

```powershell
$env:JL_ANDROID_KEYSTORE = 'D:\LocalPrivado\jl-serralheria-release.p12'
$env:JL_ANDROID_KEY_ALIAS = 'jl-serralheria'
$segredo = Read-Host 'Senha do keystore' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segredo)
try {
    $env:JL_ANDROID_KEYSTORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    flutter build apk --release --dart-define-from-file=.env.owner.json
    if ($LASTEXITCODE) { throw 'Falha ao compilar o APK release.' }
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    Remove-Item Env:JL_ANDROID_KEYSTORE_PASSWORD -ErrorAction SilentlyContinue
}
```

Na máquina de preparação, substitua a linha `Read-Host` por `$segredo = Import-Clixml -LiteralPath 'CAMINHO_PRIVADO\senha-assinatura.dpapi.xml'` para usar a senha local sem exibi-la.

O APK universal fica em `build/app/outputs/flutter-apk/app-release.apk`. Use o `apksigner` dos Android SDK Build Tools para validar a assinatura e comparar o SHA-256 do certificado com o keystore. Registre também o SHA-256 do arquivo APK para conferir a cópia entregue. [Verificação com apksigner](https://developer.android.com/tools/apksigner)

```powershell
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk
Get-FileHash build/app/outputs/flutter-apk/app-release.apk -Algorithm SHA256
```

Identifique separadamente o APK compilado com a conta de teste e o APK autorizado para o proprietário. O APK desta preparação usa a configuração existente de teste.

## Trocar a conta de teste pela conta do proprietário

1. No projeto `jl-serralheria-unisantos`, abra **Authentication → Users** e selecione ou cadastre a conta definitiva de e-mail e senha. Copie o UID. O proprietário deve receber o acesso por um canal privado. Para recuperar o acesso mais tarde, redefina a senha da mesma conta e preserve o UID. [Gerenciamento de usuários Firebase](https://firebase.google.com/docs/auth/flutter/manage-users)
2. Gere um JSON local com esse UID e recompile com a mesma chave Android. Se já houver uma instalação release de teste com o mesmo identificador, aumente o `versionCode` para o APK do proprietário, por exemplo `1.0.0+2`.
3. Prepare e valide o candidato de regras usando o mesmo JSON e o procedimento de [configuração do proprietário](../README.md#configuração-do-proprietário). O candidato fica em um diretório local ignorado pelo Git. O template base permanece com UID vazio.
4. Na ativação manual autorizada, confirme que as gravações pendentes da conta de teste foram resolvidas. Guarde uma cópia privada das regras ativas. No console do projeto correto, publique o candidato validado na janela de ativação e confira o acesso com a conta definitiva. O UID deve coincidir no APK e nas regras. A troca usa os mesmos documentos e dispensa migração. Após confirmar a leitura pela conta definitiva, retire o acesso da conta de teste conforme a política do proprietário. [Gerenciamento das regras do Firebase](https://firebase.google.com/docs/rules/manage-deploy)

## Instalação manual e atualizações

1. Transfira o APK autorizado por um canal privado e confira o hash do arquivo antes de instalá-lo. No aparelho, abra-o pelo gerenciador de arquivos. Se o Android pedir, permita temporariamente a instalação para esse aplicativo de origem e revogue essa autorização depois.
2. Em aparelhos certificados no Brasil, confira antes o fluxo de verificação exigido pelo instalador. A distribuição limitada pelo Android Developer Console é uma opção sem taxa para até 20 aparelhos, quando elegível. Se o aparelho bloquear a instalação, registre o motivo e resolva a verificação antes da entrega. [Verificação de desenvolvedor Android](https://developer.android.com/developer-verification/guides?hl=pt-BR)
3. Para atualizar, preserve o identificador do pacote e o certificado de assinatura, aumente o `versionCode` e instale o APK sobre a versão anterior. Uma instalação debug com o mesmo identificador tem outro certificado. Antes de desinstalar uma versão incompatível, confirme que as gravações foram sincronizadas e que os dados locais necessários foram preservados. Desinstalar remove os dados locais do aplicativo. [Assinatura e atualizações Android](https://developer.android.com/studio/publish/app-signing)

## Checklist de homologação em aparelho físico

- [ ] Conferir nome **JL Serralheria**, versão, certificado e SHA-256 do APK entregue.
- [ ] Instalar pelo canal previsto e verificar a abertura, inclusive com fonte ampliada e teclado visível.
- [ ] Conferir entrada, saída, retorno do segundo plano e aviso quando a conexão estiver indisponível.
- [ ] Conferir painel, listas, busca, seleção de cliente, detalhes e histórico em modo de consulta.
- [ ] Validar gravação, conflito, recuperação de pendências e atualização de status em um ambiente de teste isolado, com dados fictícios.
- [ ] Validar visualização, paginação, impressão e compartilhamento de um PDF fictício, conferindo que as notas internas ficam fora do documento.
- [ ] Instalar um APK de atualização com o mesmo certificado e `versionCode` maior. Confirmar que a versão anterior é atualizada e que os dados sincronizados continuam acessíveis.
- [ ] Confirmar a custódia da chave e o acesso do proprietário antes de entregar o APK definitivo.

Registre aparelho, versão do Android, versão do APK e resultado de cada item. O APK configurado para o projeto real deve ficar restrito a verificações de instalação e leitura na homologação. Exercite gravações e compartilhamentos com um ambiente isolado e dados fictícios.
