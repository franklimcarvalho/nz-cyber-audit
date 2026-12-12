# Como saber se houve clonagem no PC — o método usado

## A verdade primeiro

Não existe programa que, olhando um PC isolado, prove que ele foi clonado.
Clonagem bem-feita copia tudo que está no disco. O que ela **não** consegue
copiar é o hardware. Por isso o método profissional é:

> **Impressão digital + referência guardada + comparação.**
> Na entrega/instalação, colete a impressão digital e guarde fora do PC.
> Na volta, colete de novo e compare. O que mudou conta a história.

E, para imagem implantada em vários PCs: **comparar dois computadores**.
Se eles compartilham a identidade do Windows mas o hardware é diferente,
é imagem clonada sem generalização (sysprep).

## O que a impressão digital coleta

Identidade que a clonagem **copia** (vem dentro do disco):
MachineGuid, SID da máquina, ID do Windows Update, GUID/serial do volume,
GUIDs das partições, ProductId e data de instalação.

Identidade que a clonagem **não copia** (é do hardware):
série física do disco, UUID do equipamento, serial da placa-mãe/BIOS,
chave do TPM e endereços MAC físicos.

Os valores são guardados como **hash SHA-256 + últimos 4 caracteres**
(mascarado): dá para comparar sem expor os números completos no relatório.

Artefatos conferidos na auditoria: estado de sysprep (`ImageState`),
ferramentas de clonagem instaladas, limpeza do registro de segurança,
estado de ativação, logs de setup, cópias de sombra, BCD e diário USN.

## Como usar (aba Clonagem)

1. **Coletar impressão deste PC** — na entrega, instalação ou primeira visita.
2. **Salvar como referência** — guarde o arquivo fora do PC do cliente
   (seu pendrive/nuvem), de preferência com o nome do cliente preenchido.
3. **Comparar com referência** — na visita seguinte. O painel mostra o
   veredito, a pontuação e a evidência identificador por identificador.
4. **Comparar dois PCs** — escolha as impressões de dois computadores para
   detectar identidade duplicada.
5. **Salvar relatório da comparação** — texto pronto para anexar à OS.

## Como ler o resultado

- **Disco físico mudou, identidade do Windows ficou** → padrão clássico de
  clonagem/restauração para disco novo (ou troca de disco com imagem).
- **Disco e Windows iguais, placa/TPM/MAC mudaram** → disco movido ou
  clonado para outro equipamento.
- **Identidade nova no mesmo disco** → Windows reinstalado ou sysprep.
- **Dois PCs com MachineGuid/SID/volume iguais e hardware diferente** →
  imagem clonada sem sysprep.
- **Quase tudo mudou** → outro computador ou reinstalação completa.

Pontuação da comparação com referência: até 9 sem sinais; 10–29 atenção
(mudança isolada); 30–59 forte indício; 60+ muito forte.

## Causas legítimas (não acuse sem conferir)

Troca de disco ou placa em manutenção, restauração de backup, reinstalação,
imagem corporativa preparada corretamente e troca de placa de rede geram
mudanças parecidas. O método entrega **indícios fortes e rastreáveis** para
você confrontar com a ordem de serviço e com o histórico do equipamento.

## Se virar disputa séria

Preserve o equipamento sem ligar (ou o mínimo possível), não rode
"limpezas", fotografe etiquetas/seriais, guarde a referência e os relatórios
com hash, e escale para perícia forense com bloqueador de escrita e imagem
do disco com hash. Este kit é triagem profissional, não laudo pericial.
