# NZ CYBER AUDIT — histórico de versões

## 5.3 PRO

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
`MUSE-IA` reservada; autoteste com testes do plano de ação.

## 5.2 PRO
Aba Corrigir (Central de Correções + autorreparo). Ver `CORRECOES-AUTOMATICAS.md`.
