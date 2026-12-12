# O que foi corrigido da versão 4.0 para a 5.3 PRO

Auditoria do pacote `NZ-CYBER-AUDIT-4.0.zip`, item a item, e como a 5.3 PRO resolve.

## Falhas funcionais

1. **Agente não coletava periodicamente.** `Install-Agent.ps1` recebia
   `-IntervalMinutes`, mas nunca usava: a tarefa só rodava na inicialização.
   → Na 5.0, a tarefa roda na inicialização **e** repete a cada 15 min
   (configurável), com limite de tempo de execução.
2. **Descoberta de rede perdia o relatório.** `Discover-Network.ps1` gravava em
   `Central\Data\Reports\` sem criar a pasta; o erro era engolido pelo
   `SilentlyContinue`. Também era sequencial (ping um a um, sem tempo limite)
   e um nome DNS que falhasse podia reaproveitar o nome do IP anterior.
   → Scanner paralelo (48 vias), com tempo limite, achando equipamento mesmo
   sem ping, com nome, MAC, tipo provável e alertas; CSV sempre gravado.
3. **Alertas duplicados a cada ciclo.** O mesmo AnyDesk instalado gerava um
   alerta novo a cada 5 minutos, para sempre.
   → Estado de alertas: só registra **novo**, **mudança de gravidade** ou
   **resolvido**. Problema conhecido não vira spam.
4. **Uma máquina travada travava tudo.** Endpoints eram auditados um a um, sem
   tempo limite; um WinRM sem resposta segurava o ciclo inteiro.
   → Ciclo em paralelo (até 8 máquinas), tempo limite de 180 s por máquina e
   falha isolada sem derrubar as outras.
5. **Painel prometia o que não tinha.** O README mandava "cadastrar endpoints
   no painel" e clicar em "Iniciar monitoramento" — não existiam esses
   botões; era editar JSON no Bloco de Notas. A tela também congelava durante
   o ciclo e a grade tinha texto preto em fundo escuro.
   → Aba **Clientes** completa: adicionar, remover, ativar/pausar, testar,
   auditar um ou todos, ligar/desligar o automático e ver alertas. Nada trava.
6. **README anunciava recursos inexistentes**: hashes SHA-256 de arquivos
   críticos e usuários locais não eram coletados.
   → A 5.0 coleta usuários/administradores de verdade e traz **manifesto
   SHA-256 do próprio pacote** com verificação de integridade no painel e no
   autoteste. O que não existe, não é prometido.

## Precisão

7. **Só 5 verificações** (Defender ligado/desligado, firewall, software remoto)
   e nenhuma nota, recomendação ou relatório para o cliente.
   → Dezenas de verificações com **nota 0–100**, gravidade, detalhe com
   evidência e "o que fazer" em linguagem simples; relatório HTML imprimível,
   resumo para WhatsApp/e-mail, CSV e JSON; comparação antes/depois.
8. **Falso positivo de antivírus**: Defender desligado por outro antivírus
   instalado virava alerta alto.
   → A 5.0 reconhece antivírus de terceiros e classifica como informação.
9. **Silêncio quando não conseguia verificar** (sem permissão, edição do
   Windows): parecia que estava tudo certo.
   → O relatório lista explicitamente o que **não** foi possível verificar.

## Segurança e privacidade

10. **Snapshot sensível sem proteção**: processos com linha de comando inteira
    (que às vezes contém senha/token), mensagens de eventos do Windows e
    inventário completo gravados em `C:\ProgramData\NZCyberAudit` sem
    restringir permissões — e o script executado como SYSTEM morava lá.
    → Pasta restrita a **Administradores e SYSTEM**, segredos mascarados nas
    linhas de comando, eventos resumidos em contagens (sem corpo de mensagem)
    e gravação atômica do snapshot (nunca lê arquivo pela metade).
11. **Sem desinstaladores** do agente nem do monitoramento.
    → `DESINSTALAR-AGENTE.bat` e `Uninstall-MonitorTask.ps1` (também na aba Clientes).
12. **Arquivos sem BOM**: no Windows PowerShell 5.1 os acentos quebravam.
    → Scripts em UTF-8 com BOM e CRLF; `.bat` em ASCII puro.

## Uso profissional em clientes

- Abertura com **dois cliques** (sem digitar comandos), campos de
  **cliente / técnico / ordem de serviço** que vão para o relatório e para o
  nome do arquivo.
- **Modo rápido** para a visita (pula o que é lento e avisa no relatório) e
  **modo completo** para a análise precisa; o tempo da verificação é medido
  e exibido.
- **Autoteste** (`AUTOTESTE.bat`): sintaxe, arquivos, cadastro, geração de
  relatório e integridade SHA-256, antes de sair para o cliente.
- Modelo de **autorização do cliente** incluído.

Continua valendo: somente leitura, apenas em equipamentos/redes próprios ou
autorizados, sem túnel oculto, sem coleta de senhas e sem substituir
antivírus/EDR ou perícia forense.
