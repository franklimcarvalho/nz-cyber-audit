# NZCA-ClientReport.ps1 - Relatório em linguagem simples para o cliente (HTML + PDF).
# Recebe o resultado de uma ou várias varreduras do Malware Detector (local ou da rede).

$script:NZClientCategoryInfo = @{
    'Processos suspeitos'        = @('Programa suspeito em funcionamento', 'Um programa estranho está rodando agora no computador, de um jeito que vírus costumam usar.')
    'Possíveis RATs'             = @('Possível acesso remoto escondido', 'Sinais de um programa que permitiria a um criminoso controlar o computador de longe, sem você perceber.')
    'Indicadores de keylogger'   = @('Possível espião de teclado', 'Sinais de um programa que grava o que é digitado (senhas, mensagens, dados de banco).')
    'Persistência maliciosa'     = @('Programa que se esconde para voltar sempre', 'Um programa foi configurado para ligar sozinho com o Windows. Vírus fazem isso para não serem removidos.')
    'Conexões de rede'           = @('Comunicação suspeita com a internet', 'Um programa está conversando com a internet de um jeito incomum, como vírus fazem para receber ordens ou enviar dados.')
    'Alterações no Windows'      = @('Configuração do Windows alterada', 'Uma proteção ou configuração importante do Windows foi mudada, o que vírus fazem para se proteger ou desviar o seu acesso.')
    'Tarefas agendadas'          = @('Tarefa automática suspeita', 'O Windows foi programado para abrir algo sozinho em certos horários. Vírus usam isso para reaparecer.')
    'Possíveis rootkits'         = @('Sinais de vírus profundo', 'Sinais de um tipo de vírus que se esconde dentro do próprio sistema. Exige atenção técnica.')
    'Spam e adware'              = @('Propaganda, spam ou programa indesejado', 'Programas que mostram propaganda, trocam a página do navegador ou usam o computador para enviar e-mails em massa.')
    'Portas de acesso remoto'    = @('Porta de entrada aberta na rede', 'O aparelho está com uma "porta" aberta que programas espiões costumam usar.')
}

function Get-NZClientVerdict {
    # Resultado simples por computador: Ok / Atencao / Perigo / NaoVerificado
    param($Item)
    if ($Item.Error -or -not $Item.Scan) { return 'NaoVerificado' }
    $c = $Item.Scan.Counts
    if ([int]$c.Critico + [int]$c.Alto -gt 0) { return 'Perigo' }
    if ([int]$c.Medio + [int]$c.Baixo -gt 0) { return 'Atencao' }
    return 'Ok'
}

function Export-NZClientReport {
    param([Parameter(Mandatory)]$Items,   # lista de @{ Computer; Scan; Error }
          [string]$Directory = (Join-Path (Get-NZRootPath) 'Reports'),
          [string]$ClientName = '', [string]$Technician = '', [string]$ServiceOrder = '',
          $PortProbe = @(), [bool]$Pdf = $true)
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $Items = @($Items)
    $h = { param($x) ConvertTo-NZHtmlText ([string]$x) }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safe = if ($ClientName) { ($ClientName -replace '[^\w\-]', '_') } else { 'Cliente' }
    $base = Join-Path $Directory ("NZCA-Relatorio-Cliente-{0}-{1}" -f $safe, $stamp)

    $verd = @{}; foreach ($it in $Items) { $verd[$it.Computer] = Get-NZClientVerdict $it }
    $nOk = @($Items | Where-Object { $verd[$_.Computer] -eq 'Ok' }).Count
    $nAt = @($Items | Where-Object { $verd[$_.Computer] -eq 'Atencao' }).Count
    $nPe = @($Items | Where-Object { $verd[$_.Computer] -eq 'Perigo' }).Count
    $nNo = @($Items | Where-Object { $verd[$_.Computer] -eq 'NaoVerificado' }).Count
    $probe = @($PortProbe | Where-Object { $_ })

    $head = if ($nPe -gt 0) { @('#c62828', 'Foram encontrados sinais de perigo', 'Recomendamos agir logo. Veja abaixo o que foi achado e o que fazer.') }
            elseif ($nAt -gt 0 -or $probe.Count -gt 0) { @('#ef8f00', 'Há pontos de atenção', 'Nada grave foi confirmado, mas existem itens que merecem revisão.') }
            elseif ($nOk -gt 0) { @('#2e7d32', 'Nenhum sinal de vírus encontrado', 'Os computadores verificados não apresentaram sinais de infecção nesta análise.') }
            else { @('#546e7a', 'Não foi possível verificar', 'Nenhum computador pôde ser analisado. Veja os detalhes abaixo.') }

    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.AppendLine('<title>Relatório de segurança da sua rede</title>')
    [void]$sb.AppendLine(@'
<style>
*{-webkit-print-color-adjust:exact;print-color-adjust:exact;box-sizing:border-box}
body{font:15px/1.6 "Segoe UI",Arial,sans-serif;margin:0;background:#f3f6f9;color:#1c2a39}
.wrap{max-width:900px;margin:0 auto;padding:28px 20px 50px}
h1{margin:0;font-size:26px;color:#0b3d66} h2{color:#0b3d66;margin:30px 0 8px;font-size:20px;border-bottom:2px solid #d5e1ec;padding-bottom:6px}
.meta{color:#5b6b7b;font-size:13px;margin:4px 0 18px}
.hero{border-radius:14px;color:#fff;padding:22px 24px;margin:10px 0 18px}
.hero b{font-size:24px;display:block;margin-bottom:4px}
.cards{display:flex;gap:10px;flex-wrap:wrap;margin:14px 0}
.card{flex:1;min-width:150px;background:#fff;border-radius:12px;padding:14px;text-align:center;border:1px solid #d5e1ec}
.card .n{font-size:30px;font-weight:700}
.pc{background:#fff;border:1px solid #d5e1ec;border-radius:12px;padding:16px 18px;margin:14px 0}
.pc h3{margin:0 0 6px;font-size:18px}
.tag{display:inline-block;color:#fff;border-radius:20px;padding:2px 12px;font-size:13px;font-weight:600}
.item{page-break-inside:avoid;border-left:5px solid #ccc;background:#f8fafc;margin:10px 0;padding:10px 14px;border-radius:0 8px 8px 0}
.item b{display:block}
.small{font-size:13px;color:#5b6b7b}
.path{font-family:Consolas,monospace;font-size:13px;background:#eef3f8;padding:2px 6px;border-radius:4px;word-break:break-all}
ol li,ul li{margin:6px 0}
.sign{margin-top:36px;display:flex;gap:40px}.sign div{flex:1;border-top:1px solid #8aa;padding-top:6px;font-size:13px;color:#5b6b7b}
</style></head><body><div class="wrap">
'@)
    [void]$sb.AppendLine('<h1>Relatório de segurança da sua rede</h1>')
    $meta = @(('Data: ' + (Get-Date -Format 'dd/MM/yyyy HH:mm')))
    if ($ClientName) { $meta = @('Cliente: ' + $ClientName) + $meta }
    if ($ServiceOrder) { $meta += ('OS: ' + $ServiceOrder) }
    if ($Technician) { $meta += ('Técnico: ' + $Technician) }
    $meta += 'NZ Informática'
    [void]$sb.AppendLine('<div class="meta">' + (& $h ($meta -join '  |  ')) + '</div>')
    [void]$sb.AppendLine(('<div class="hero" style="background:{0}"><b>{1}</b>{2}</div>' -f $head[0], (& $h $head[1]), (& $h $head[2])))
    [void]$sb.AppendLine('<div class="cards">')
    foreach ($cd in @(@($Items.Count, 'computador(es) na lista', '#0b3d66'), @($nOk, 'sem sinais de vírus', '#2e7d32'), @($nAt, 'com atenção', '#ef8f00'), @($nPe, 'em perigo', '#c62828'), @($nNo, 'não verificado(s)', '#546e7a'))) {
        [void]$sb.AppendLine(('<div class="card"><div class="n" style="color:{0}">{1}</div>{2}</div>' -f $cd[2], $cd[0], (& $h $cd[1])))
    }
    [void]$sb.AppendLine('</div>')
    [void]$sb.AppendLine('<h2>O que foi verificado</h2><p>Procuramos nos computadores da rede sinais de: <b>vírus e programas maliciosos</b>, acesso remoto escondido, espiões de teclado, programas que se instalam para voltar sempre, comunicação suspeita com a internet, alterações perigosas no Windows, <b>spam e propaganda indesejada (adware)</b> e sinais de vírus que se escondem no sistema.</p>')

    $style = @{ Ok = @('#2e7d32', 'Sem sinais de vírus'); Atencao = @('#ef8f00', 'Atenção'); Perigo = @('#c62828', 'Perigo'); NaoVerificado = @('#546e7a', 'Não verificado') }
    $lvlStyle = @{ Critico = @('#c62828', 'Muito grave'); Alto = @('#e65100', 'Grave'); Medio = @('#ef8f00', 'Atenção'); Baixo = @('#1976d2', 'Observação'); Info = @('#78909c', 'Informação') }
    [void]$sb.AppendLine('<h2>Resultado por computador</h2>')
    foreach ($it in $Items) {
        $v = $verd[$it.Computer]; $st = $style[$v]
        [void]$sb.AppendLine(('<div class="pc"><h3>{0} <span class="tag" style="background:{1}">{2}</span></h3>' -f (& $h $it.Computer), $st[0], $st[1]))
        if ($v -eq 'NaoVerificado') {
            [void]$sb.AppendLine('<p>Não conseguimos analisar este computador (desligado, sem permissão de acesso remoto ou bloqueado pelo firewall). Isso <b>não significa</b> que esteja limpo: ele precisa ser verificado diretamente.</p>')
        } else {
            $threats = @($it.Scan.Threats | Where-Object { $_.Level -ne 'Info' })
            if ($threats.Count -eq 0) { [void]$sb.AppendLine('<p>Nenhum sinal de vírus, espião, spam ou programa indesejado foi encontrado nesta análise.</p>') }
            foreach ($t in $threats) {
                $ci = $script:NZClientCategoryInfo[[string]$t.Category]
                $ls = $lvlStyle[[string]$t.Level]
                $what = if ($ci) { $ci[0] } else { [string]$t.Category }
                $mean = if ($ci) { $ci[1] } else { [string]$t.Detail }
                $loc = Get-NZThreatLocation $t
                [void]$sb.AppendLine(('<div class="item" style="border-left-color:{0}"><span class="tag" style="background:{0}">{1}</span> <b>{2}</b>' -f $ls[0], $ls[1], (& $h $what)))
                [void]$sb.AppendLine(('<div>{0}</div>' -f (& $h $t.Title)))
                [void]$sb.AppendLine(('<div class="small"><b style="display:inline">O que significa:</b> {0}</div>' -f (& $h $mean)))
                if ($loc) { [void]$sb.AppendLine(('<div class="small"><b style="display:inline">Onde está o arquivo:</b> <span class="path">{0}</span></div>' -f (& $h $loc))) }
                [void]$sb.AppendLine(('<div class="small"><b style="display:inline">O que fazer:</b> {0}</div></div>' -f (& $h $t.Recommendation)))
            }
        }
        [void]$sb.AppendLine('</div>')
    }
    if ($probe.Count -gt 0) {
        [void]$sb.AppendLine('<h2>Aparelhos com portas suspeitas abertas</h2><p>Estes aparelhos têm "portas" de rede que programas espiões costumam usar. Pode ser um programa legítimo, por isso precisam ser conferidos.</p><ul>')
        foreach ($p in $probe) { [void]$sb.AppendLine(('<li><b>{0}</b>: {1}</li>' -f (& $h $p.Computer), (& $h $p.Title))) }
        [void]$sb.AppendLine('</ul>')
    }
    [void]$sb.AppendLine('<h2>Próximos passos</h2><ol>')
    if ($nPe -gt 0) { [void]$sb.AppendLine('<li><b>Computadores em perigo:</b> evite digitar senhas e fazer operações bancárias neles até a limpeza. Podemos isolar da rede, remover os arquivos maliciosos e trocar as senhas importantes.</li>') }
    if ($nAt -gt 0) { [void]$sb.AppendLine('<li><b>Computadores com atenção:</b> revisar os itens listados e remover programas e extensões que você não reconhece.</li>') }
    if ($nNo -gt 0) { [void]$sb.AppendLine('<li><b>Não verificados:</b> agendar uma verificação direta nesses computadores.</li>') }
    [void]$sb.AppendLine('<li>Manter o Windows e o antivírus atualizados e fazer cópia de segurança (backup) dos arquivos importantes.</li><li>Não abrir anexos nem links de mensagens desconhecidas; desconfiar de arquivos <b>.js</b>, <b>.vbs</b>, <b>.exe</b> e <b>.zip</b> recebidos por e-mail ou WhatsApp.</li><li>Repetir esta verificação periodicamente.</li></ol>')
    [void]$sb.AppendLine('<h2>Importante saber</h2><p class="small">Esta análise procura sinais e comportamentos suspeitos; não substitui um antivírus completo nem uma perícia. Não encontrar nada reduz o risco, mas não garante 100% que o computador esteja limpo. Itens apontados são indícios e foram conferidos antes de qualquer remoção. Todo arquivo removido fica guardado em quarentena e pode ser restaurado, exceto quando a exclusão definitiva for autorizada por você.</p>')
    [void]$sb.AppendLine('<div class="sign"><div>NZ Informática / técnico responsável</div><div>Cliente (ciente)</div></div>')
    [void]$sb.AppendLine('</div></body></html>')
    $htmlPath = $base + '.html'
    $sb.ToString() | Set-Content -LiteralPath $htmlPath -Encoding UTF8
    $files = @($htmlPath)
    if ($Pdf) { $pdfPath = Convert-NZHtmlToPdf -HtmlPath $htmlPath -PdfPath ($base + '.pdf'); if ($pdfPath) { $files += $pdfPath } }
    return $files
}
