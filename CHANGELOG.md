# NZ CYBER AUDIT — histórico de versões

## 5.3 PRO

**RELATÓRIO PARA O CLIENTE LEIGO** (HTML + PDF): linguagem simples, semáforo por computador (sem sinais / atenção / perigo / não verificado), o que significa cada achado, **onde está o arquivo**, o que fazer e campo de assinatura. Botão nas abas Malware e Malware na rede. Nova detecção de **spam e adware** (PC enviando e-mail em massa, programas indesejados e extensões suspeitas do navegador). Ao iniciar, o nome do PC e a rede local já vêm preenchidos.

**MALWARE NA REDE** (aba nova): procura sinais de vírus em outros PCs da rede. (1) sonda de portas típicas de RAT/backdoor, sem senha; (2) varredura completa do Malware Detector em cada PC via WinRM, com conta administradora autorizada (senha só em memória); (3) CORRIGIR (quarentena reversível) ou **EXCLUIR** arquivos maliciosos, com confirmação dupla; (4) relatório HTML + PDF por computador. Também há **EXCLUIR ARQUIVOS** na aba Malware e **EXCLUIR** dentro da Quarentena. Exclusão recusa arquivos do sistema e guarda o SHA-256 no registro. Veja `MALWARE-DETECTOR.md`.

**Painel redesenhado:** navegação lateral com ícones (no lugar das abas), cabeçalho com degradê que mostra a seção atual, cartões com faixa de destaque, tabelas zebradas, botões com efeito ao passar o mouse, status de Administrador na lateral e, no Início, cartão e botão do Malware Detector. A janela ficou maior (1360x820) para acomodar a lateral.

**MALWARE DETECTOR** (aba Malware, `DETECTAR-MALWARE.bat`, `Detectar-Malware.ps1`): processos suspeitos, RATs, keyloggers, persistência, conexões, alterações no Windows, tarefas agendadas, rootkits, nível de risco, correções com quarentena reversível e relatório HTML + PDF. Veja `MALWARE-DETECTOR.md`.

**Novas verificações (agente):**
- Windows 10 sem suporte de segurança / Windows 11 em versão antiga.
- Exclusões do Defender (amplas ou de tipos de arquivo de risco).
- Logon automático (com senha legível no registro), Winlogon Shell/Userinit alterados.
- WDigest ligado (senha legível na memória).
- Persistência: IFEO Debugger, AppInit_DLLs, assinaturas WMI.
- Arquivo hosts redirecionando bancos ou bloqueando antivírus/atualizações.
- Proxy/script de proxy configurado e DNS fora dos conhecidos.
- Registro Remoto em execução, PowerShell 2.0 ativado.
- Novo bloco `Hardening` no JSON do relatório.

**Relatórios:** novo **Plano de ação** (resolver agora / até 30 dias / quando
possível) no HTML e no resumo em texto.

**Pacote:** `Gerar-Manifesto.ps1` (regenera o SHA-256 depois de mudar arquivos;
o cadastro de clientes `endpoints.json` não entra mais no manifesto, para a
integridade não acusar "alterado" quando você cadastra um cliente); pasta
autoteste com testes do plano de ação.

## 5.2 PRO
Aba Corrigir (Central de Correções + autorreparo). Ver `CORRECOES-AUTOMATICAS.md`.
