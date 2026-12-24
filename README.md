# GmailBar

<img src="assets/icon.png" width="128" alt="Ícone do GmailBar" align="left" />

Cliente nativo de Gmail para a barra de menu do macOS — leve, sem ícone na Dock, com notificações nativas e pré-visualização do email.

<br clear="left"/>

<p align="center">
  <img src="assets/screenshot-menubar.png" width="420" alt="Ícone do GmailBar na barra de menu" />
  <img src="assets/screenshot-menubar-unread.png" width="420" alt="Ícone do GmailBar a vermelho com emails por ler" /><br/>
  <sub>Ícone na barra de menu — normal e com emails por ler</sub>
</p>

<p align="center">
  <img src="assets/screenshot-window.png" width="420" alt="Janela do GmailBar aberta" /><br/>
  <sub>Janela aberta a partir do ícone (conteúdo dos emails ocultado neste exemplo)</sub>
</p>

## Porquê

Criado para substituir a antiga app "Go for Gmail", que acumulava vários GB de RAM em segundo plano e mostrava avisos de "navegador não suportado" (usava um motor de browser desatualizado). O GmailBar usa o WebKit nativo do macOS e **só carrega o Gmail completo quando abres a janela** — em segundo plano ocupa apenas alguns MBs.

## Funcionalidades

- Fica só na barra de menu, sem ícone na Dock
- Verificação de novos emails em segundo plano (leve, via feed do Gmail) a cada 5 segundos
- Notificação nativa com remetente, assunto e pré-visualização do email
- Clicar na notificação abre o email diretamente
- Ícone muda para vermelho com a contagem de não lidos
- Janela redimensionável, com sessão de login do Google persistente
- Links dentro dos emails abrem no navegador predefinido do sistema, não dentro da app
- Inicia automaticamente com o sistema (login item)
- Binário universal (Apple Silicon + Intel)

## Como poupa memória

Carregar o Gmail completo (a interface web, com todo o JavaScript e DOM) custa sempre uns 1-1,2GB de RAM num processo `WebKit.WebContent` — é o mesmo que acontece com um separador do Gmail no Chrome ou no Safari, só que aqui fica isolado da app em vez de se misturar com o resto do browser.

Para não pagar esse custo o tempo todo, o GmailBar separa as duas coisas:

- **Em segundo plano** (janela fechada): a app não tem nenhuma página do Gmail carregada. Em vez disso, faz um pedido leve e periódico (a cada 5 segundos) ao feed Atom do próprio Gmail (`mail.google.com/mail/feed/atom`), usando a sessão de login já guardada, só para saber a contagem de não lidos e os dados do email mais recente (remetente, assunto, excerto). Isto pesa uns KBs, não GBs.
- **Ao abrir a janela**: só aí é criado o `WKWebView` com o Gmail completo (demora um instante a carregar, como abrir um separador novo).
- **Ao fechar a janela**: esse `WKWebView` é destruído imediatamente, libertando logo o ~1,2GB. A próxima vez que abrires, recarrega do zero.

O resultado: a app passa de ~1,2GB sempre ligados para uns 20-30MB quando está só a vigiar em segundo plano, sem perder as notificações em tempo quase real.

## Requisitos

- macOS 13 Ventura ou superior
- Xcode Command Line Tools (`xcode-select --install`)

## Instalar

### Opção 1: descarregar já compilado

1. Vai a [Releases](https://github.com/mellodjpt/GmailBar/releases/latest) e descarrega o `GmailBar-v1.0.0.zip`
2. Descompacta e arrasta o `GmailBar.app` para `/Applications`
3. Abre a app

### Opção 2: compilar a partir do código

```bash
git clone https://github.com/mellodjpt/GmailBar.git
cd GmailBar
./build.sh
cp -R GmailBar.app /Applications/
open /Applications/GmailBar.app
```

Em qualquer uma das opções: a app é assinada localmente ("ad-hoc", sem certificado pago da Apple), por isso da primeira vez que a abrires o macOS pode bloquear. Faz Control-clique no ícone → "Abrir", ou corre:

```bash
xattr -cr /Applications/GmailBar.app
```

Na primeira abertura, a app pede autorização para enviar notificações e faz login na tua conta Google através do ecrã normal do Gmail — a sessão fica guardada para as próximas vezes.

## Como usar

- Clica no ícone do envelope na barra de menu para abrir/fechar a janela do Gmail
- Clique direito no ícone: Atualizar, Abrir no navegador, Sair
- Quando chega um email novo, o ícone fica vermelho e aparece uma notificação com remetente, assunto e um excerto do email — clicar na notificação abre esse email

## Desinstalar

Remove `/Applications/GmailBar.app` e, em Definições do Sistema → Geral → Itens de Início de Sessão, remove o GmailBar da lista.

## Licença

MIT — ver [LICENSE](LICENSE).
