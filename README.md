[![CI](https://github.com/franklimcarvalho/nz-cyber-audit/actions/workflows/ci.yml/badge.svg)](https://github.com/franklimcarvalho/nz-cyber-audit/actions/workflows/ci.yml)

# NZ CYBER AUDIT 5.3 PRO

Auditoria defensiva de segurança para Windows 10/11 (Windows PowerShell 5.1,
já incluso no Windows), feita para trabalho profissional em computadores de
clientes: verificação rápida na visita, relatório pronto para entregar e
monitoramento de vários computadores sem alerta duplicado.

## Abrir (dois cliques)

Extraia a pasta e dê dois cliques em **`ABRIR-COMO-ADMINISTRADOR.bat`**
(verificação completa) ou `ABRIR-NZ-CYBER-AUDIT.bat` (parcial).
Antes de sair para o cliente, rode **`AUTOTESTE.bat`** uma vez.

## Abas do painel

- **Início** — botões grandes, nota da última verificação e campos de
  cliente / técnico / ordem de serviço (vão para o relatório) e modo
  **rápido** (visita) ou **completo** (mais preciso).
- **Verificar este PC** — nota 0–100 e problemas do mais grave ao menos
  grave, com detalhe e "o que fazer"; filtro e busca; relatório bonito e
  resumo para o cliente.
- **Rede local** — detecta a rede, lista quem está ligado nela (nome, MAC,
  tipo provável) e alerta serviços expostos (Telnet, FTP, RDP, VNC).
- **Outro computador** — auditoria remota autorizada via WinRM, com teste de
  conexão antes.
- **Malware** — Malware Detector: processos suspeitos, RATs, keyloggers, persistência, conexões, tarefas, rootkits, risco por nível, **correção com quarentena reversível** e relatório HTML + PDF (`MALWARE-DETECTOR.md`).
- **Malware na rede** — procura vírus/RATs em outros PCs da rede (sonda de portas + varredura via WinRM) e permite corrigir (quarentena) ou excluir os arquivos maliciosos. Somente em computadores seus ou autorizados.
- **Clonagem** — impressão digital do PC (disco, volume, identidade do Windows, placa, TPM, MACs) para guardar como referência e comparar depois; também compara dois PCs em busca de identidade duplicada. Método e limites em `CLONAGEM-COMO-FUNCIONA.md`.
- **Clientes** — cadastro dos computadores dos clientes; **monitorar todos
  agora** em paralelo (tempo limite por máquina, alertas só quando algo muda)
  e monitoramento automático a cada 15 minutos, ligável/desligável na tela.
- **Relatórios** — abrir, excluir e comparar auditorias (antes x depois).
- **Ajuda** — guia rápido, atalhos para as telas do Windows, verificação de
  integridade SHA-256 e autoteste.

## Relatórios (pasta `Reports`)

HTML imprimível com inventário técnico, resumo `.txt` para WhatsApp/e-mail,
CSV dos achados e JSON completo para comparação. O nome do arquivo inclui o
cliente quando informado. Dados do monitoramento ficam em `Data\`
(snapshots, alertas e último status).

## Agente nos computadores dos clientes

1. Copie a pasta `Agent` para o computador do cliente (com autorização —
   modelo em `MODELO-AUTORIZACAO.txt`).
2. Execute `INSTALAR-AGENTE.bat` como Administrador. Ele instala o coletor em
   `C:\ProgramData\NZCyberAudit` (pasta restrita a Administradores/SYSTEM),
   cria tarefa que coleta snapshot rápido na inicialização e a cada 15 min e
   **não abre porta nenhuma**.
3. Para a Central auditar remotamente, o WinRM precisa estar ativo no cliente
   conforme a política dele (domínio: GPO/Kerberos; workgroup: rede privada
   confiável ou WinRM HTTPS com certificado). Nunca em rede pública, nunca
   `TrustedHosts=*`.
4. Para remover: `DESINSTALAR-AGENTE.bat` no cliente.

## Monitoramento automático na sua máquina

Aba **Clientes** → *Monitoramento automático (15 min)*, ou
`Central\INSTALAR-MONITORAMENTO.bat`. Roda enquanto você estiver logado,
usando suas credenciais de rede. Em domínio, `Install-MonitorTask.ps1
-RunAsSystem` roda como SYSTEM. Desligar: botão na aba ou
`Central\Uninstall-MonitorTask.ps1`.

## O que é verificado

Antivírus (inclusive de terceiros), firewall, Windows Update, UAC, Secure
Boot, TPM, BitLocker, SMBv1, RDP+NLA, WinRM, contas, portas em escuta,
conexões, compartilhamentos, programas de acesso remoto, inicialização,
tarefas, serviços, processos, eventos de 7 dias (modo completo),
certificados, disco e tempo sem reiniciar. O relatório lista o que não foi
possível verificar em vez de fingir que está tudo certo.

## Limites e segurança operacional

- Somente leitura: não apaga arquivos, não desliga serviços, não encerra
  processos, não explora portas, não coleta senhas (segredos em linha de
  comando são mascarados).
- Não é antivírus/EDR nem perícia forense. Item listado (AnyDesk instalado,
  porta aberta) não prova invasão — é ponto para confirmar autorização.
- Relatórios e `Data\` são sensíveis: guarde com controle de acesso.
- Use apenas em equipamentos/redes próprios ou com autorização expressa.
- Correções em relação à 4.0: veja `CORRECOES-DA-V4.md`.


NOVO NA 5.2 e 5.3: aba Corrigir (Central de Correções + autorreparo do sistema). Veja CORRECOES-AUTOMATICAS.md.

NOVO NA 5.3: 12 verificações a mais (suporte do Windows, exclusões do Defender, hosts, proxy/DNS, persistência), Plano de ação nos relatórios. Veja `CHANGELOG.md`.
