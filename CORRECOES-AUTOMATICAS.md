# Central de Correções — como funciona

Na aba **Corrigir**, o sistema lê a última verificação e monta a lista do que
dá para resolver. Nada é aplicado sem o seu clique e a sua confirmação.

## Três tipos de correção

- **Automática segura** — pode aplicar todas de uma vez: reativar antivírus,
  atualizar assinaturas, varredura rápida, ligar firewall, reativar Windows
  Update, exigir NLA no RDP, desativar conta de convidado.
- **Automática com cautela** — aplicar uma a uma, lendo o aviso: desativar
  RDP/WinRM (perde acesso remoto), desativar SMBv1, reativar UAC, proteção
  LSA, bloqueio de conta, varredura completa, reiniciar em 2 minutos.
- **Guiada** — o sistema abre a tela certa do Windows e você decide:
  BitLocker (chave de recuperação), Secure Boot/TPM (UEFI), desinstalar
  programa de acesso remoto, apagar arquivos para liberar disco, senhas e
  administradores, certificados, ativação, portas expostas.

## Segurança do processo

1. Antes de corrigir, o sistema tenta criar um **ponto de restauração**
   ("NZ CYBER AUDIT - antes das correcoes"). Se não conseguir, avisa no registro.
2. Cada correção aplicada ou que falhou fica em **Reports\Correcoes-*.txt**,
   com data, computador e usuário — serve como comprovante para o cliente.
3. Correções que pedem reinicialização são marcadas na tabela e no registro.
4. Depois de corrigir, rode **Verificar este PC** de novo e compare a nota
   (antes/depois na aba Relatórios).

## Autorreparo do próprio sistema

Na mesma aba, **Verificar o próprio sistema** confere pastas, cadastro de
clientes, integridade dos arquivos, gravação de relatórios, PowerShell,
serviços (Defender, Windows Update, WinRM) e as tarefas do agente e do
monitoramento. **Corrigir problemas do sistema** recria pastas, repara
cadastro corrompido (guardando backup do arquivo quebrado), reinicia
serviços parados e reinstala agente/monitoramento.

Se a integridade acusar arquivo alterado, o conserto é baixar o pacote
original novamente — o sistema não baixa nada sozinho.
