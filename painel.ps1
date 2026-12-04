param([int]$Porta = 8099)
$ErrorActionPreference = 'Stop'
$Cfg = Join-Path $env:APPDATA 'PainelSYM'
$credPadrao = Join-Path $Cfg 'cred.xml'
$Bases = [ordered]@{}
(Get-Content (Join-Path $PSScriptRoot 'bases.json') -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | % {
    $h = @{}; $_.Value.PSObject.Properties | % { $h[$_.Name] = $_.Value }
    if ($h.Cred) { $h.Cred = Join-Path $Cfg $h.Cred; if (-not (Test-Path $h.Cred)) { $h.Remove('Cred') } }
    $Bases[$_.Name] = $h
}
function Get-Cred($arq) {
    if ($arq -and (Test-Path $arq)) { return Import-Clixml $arq }
    if (Test-Path $credPadrao) { return Import-Clixml $credPadrao }
    $d = Join-Path $PSScriptRoot 'conexao.dat'
    if (Test-Path $d) { $cx = @(Get-Content $d); return New-Object PSCredential($cx[0], (ConvertTo-SecureString ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($cx[1]))) -AsPlainText -Force)) }
    throw 'SEMLOGIN'
}
function Get-Rows($base, [string]$sql) {
    $b = $Bases[$base]
    $creds = @(Get-Cred (Join-Path $Cfg "cred_$base.xml"))
    foreach ($f in (Join-Path $Cfg 'cred.xml'), (Join-Path $env:USERPROFILE '.claude\sym_db_cred_symcons.xml')) { if (Test-Path $f) { $creds += Import-Clixml $f } }
    $c = $null
    foreach ($cred in $creds) {
        $cs = "Data Source=$($b.Server);Initial Catalog=$($b.Database);User ID=$($cred.UserName);Password=$($cred.GetNetworkCredential().Password);TrustServerCertificate=True;Connection Timeout=15;ApplicationIntent=ReadOnly"
        $c = New-Object System.Data.SqlClient.SqlConnection $cs
        try { $c.Open(); break } catch { $c.Dispose(); $c = $null; $erroLogin = $_; if ($_.Exception.InnerException.Number -ne 18456) { throw } }
    }
    if (-not $c) { throw $erroLogin }
    try {
        $cmd = $c.CreateCommand(); $cmd.CommandText = "SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED; $sql"; $cmd.CommandTimeout = 60
        $dt = New-Object System.Data.DataTable
        [void](New-Object System.Data.SqlClient.SqlDataAdapter $cmd).Fill($dt)
        $out = New-Object System.Collections.ArrayList
        foreach ($r in $dt.Rows) {
            $h = [ordered]@{}
            foreach ($col in $dt.Columns) { $v = $r[$col]; $h[$col.ColumnName] = if ($v -is [DBNull]) { $null } else { $v } }
            [void]$out.Add([pscustomobject]$h)
        }
        return ,$out.ToArray()
    } finally { $c.Close() }
}

function Lista($arr) { if ($null -eq $arr) { return @() } return @($arr) }
function Ids($arr, $campo) { $v = @(Lista $arr | ForEach-Object { $_.$campo } | Where-Object { $null -ne $_ } | Select-Object -Unique); if ($v.Count -eq 0) { '0' } else { $v -join ',' } }
function Problema($nivel, $titulo, $detalhe, $onde) { [pscustomobject]@{ nivel = $nivel; titulo = $titulo; detalhe = $detalhe; onde = $onde } }

function Api-Vidros($base) {
    Get-Rows $base @"
SELECT p.produto_id id, p.produto_codigo cod, p.produto_descricao des, ISNULL(p.produto_inativo,0) ina,
 (SELECT RTRIM(pp.produto_codigo) FROM PRODUTO pp WHERE pp.produto_id=p.produto_idpai) pai,
 (SELECT COUNT(*) FROM PRODUTO x WHERE x.produto_idfab=p.produto_id AND x.produto_id<>p.produto_id AND ISNULL(x.produto_inativo,0)=0) usos,
 MAX(CASE WHEN t.atributotipo_descricao LIKE 'Refer%' THEN c.atributocad_descricao END) ref,
 MAX(CASE WHEN t.atributotipo_descricao = 'Cor' THEN c.atributocad_descricao END) cor,
 MAX(CASE WHEN t.atributotipo_descricao = 'Espessura' THEN c.atributocad_descricao END) esp
FROM PRODUTO p
LEFT JOIN PRODUTOATRIBUTOVALOR v ON v.produto_id = p.produto_id AND ISNULL(v.produtoatributo_inativo,0)=0
LEFT JOIN PRODUTOATRIBUTOCADASTRO c ON c.atributocad_id = v.atributocad_id
LEFT JOIN PRODUTOATRIBUTO a ON a.atributo_id = c.atributo_id
LEFT JOIN PRODUTOATRIBUTOTIPO t ON t.atributotipo_id = a.atributotipo_id
WHERE p.produto_idfab = p.produto_id OR p.produto_idpai IN (SELECT produto_idfab FROM PRODUTOGRUPO WHERE produto_idfab IS NOT NULL)
GROUP BY p.produto_id, p.produto_codigo, p.produto_descricao, p.produto_inativo, p.produto_idpai
ORDER BY ref, cor, esp
"@
}

function Api-Cadeia($base, [int]$f) {
    $fab = (Get-Rows $base "SELECT p.produto_id id,p.produto_codigo cod,p.produto_descricao des,ISNULL(p.produto_inativo,0) ina,p.produto_peso peso,p.produto_idpai pai FROM PRODUTO p WHERE p.produto_id=$f")[0]
    $atr = Get-Rows $base "SELECT v.atributocad_id cad,a.atributo_sigla sig,t.atributotipo_descricao tipo,c.atributocad_descricao des,c.atributocad_produtocodigo cod,c.atributocad_valor1 valor1 FROM PRODUTOATRIBUTOVALOR v JOIN PRODUTOATRIBUTOCADASTRO c ON c.atributocad_id=v.atributocad_id JOIN PRODUTOATRIBUTO a ON a.atributo_id=c.atributo_id LEFT JOIN PRODUTOATRIBUTOTIPO t ON t.atributotipo_id=a.atributotipo_id WHERE v.produto_id=$f AND ISNULL(v.produtoatributo_inativo,0)=0"
    $sym = $null
    if ($fab.pai) { $sym = (Get-Rows $base "SELECT p.produto_id id,p.produto_codigo cod,p.produto_descricao des,p.produto_wizardcodigo wiz,g.grupo_descricao grupo FROM PRODUTO p LEFT JOIN PRODUTOGRUPO g ON g.grupo_id=p.grupo_id WHERE p.produto_id=$($fab.pai)")[0] }

    $lig = Get-Rows $base @"
SELECT p.produto_id id,p.produto_codigo cod,p.produto_descricao des,ISNULL(p.produto_inativo,0) ina,p.empresa_id emp,p.produto_idpai pai,pp.produto_codigo paicod,pp.produto_descricao paides,
 r.roteiro_id rot,r.roteiro_descricao rotdes,ISNULL(r.roteiro_inativo,0) rotina,g.grupo_id gid,g.grupo_descricao grupo,g.produtotipo_codigo tipo,g.produto_idfab gfab,
 (SELECT COUNT(*) FROM PRODUTO d WHERE d.produto_codigo=p.produto_codigo AND d.empresa_id=p.empresa_id AND ISNULL(d.produto_inativo,0)=0) dup
FROM PRODUTO p JOIN PRODUTOGRUPO g ON g.grupo_id=p.grupo_id
LEFT JOIN PRODUTO pp ON pp.produto_id=p.produto_idpai
LEFT JOIN PRODUCAOROTEIRO r ON r.roteiro_id=COALESCE(p.roteiro_id,pp.roteiro_id)
WHERE p.produto_idfab=$f AND p.produto_id<>$f
ORDER BY g.produtotipo_codigo,p.produto_codigo
"@
    $chapas = @(Lista $lig | Where-Object { $_.tipo -eq '01' })
    $acab = @(Lista $lig | Where-Object { $_.tipo -eq '04' })
    $outros = @(Lista $lig | Where-Object { $_.tipo -ne '01' -and $_.tipo -ne '04' })

    $gids = Ids $lig 'gid'
    $assin = Get-Rows $base "SELECT g.grupo_id gid,g.grupo_descricao grupo,STRING_AGG(a.atributo_sigla,'+') WITHIN GROUP (ORDER BY a.atributo_sigla) lig FROM PRODUTOGRUPOATRIBUTO ga JOIN PRODUTOATRIBUTO a ON a.atributo_id=ga.atributo_id JOIN PRODUTOGRUPO g ON g.grupo_id=ga.grupo_id WHERE ga.grupoatributo_vinculoMP=1 AND ga.grupo_id IN ($gids) GROUP BY g.grupo_id,g.grupo_descricao"

    $pais = Ids $acab 'pai'
    $est = Get-Rows $base "SELECT ep.produto_id pai,e.proestilo_id id,e.proestilo_descricao des,ep.proespro_condicao cond FROM PRODUTOESTILOPRODUTO ep JOIN PRODUTOESTILO e ON e.proestilo_id=ep.proestilo_id WHERE ep.produto_id IN ($pais) ORDER BY e.proestilo_id"
    $eids = Ids $est 'id'
    $lay = Get-Rows $base "SELECT le.proestilo_id est,l.layer_id id,l.layer_descricao des,ISNULL(l.layer_ativo,1) ativo FROM PRODUCAOLAYERESTILO le JOIN PRODUCAOLAYER l ON l.layer_id=le.layer_id WHERE le.proestilo_id IN ($eids) ORDER BY l.layer_id"
    $proj = Get-Rows $base @"
SELECT pc.proestilo_id est,COALESCE(pl.layer_id,pc.layer_id) layer,pr.produto_id id,pr.produto_codigo cod,pr.produto_descricao des,COUNT(*) pecas
FROM PRODUTOPCPPECA pc JOIN PRODUTO pr ON pr.produto_id=pc.produto_id
LEFT JOIN PRODUTOPCPPECALAYER pl ON pl.pcppeca_id=pc.pcppeca_id
WHERE pc.proestilo_id IN ($eids) AND ISNULL(pr.produto_inativo,0)=0
GROUP BY pc.proestilo_id,COALESCE(pl.layer_id,pc.layer_id),pr.produto_id,pr.produto_codigo,pr.produto_descricao
"@

    $cads = @(Lista $atr | Where-Object { $_.tipo -match '^(Refer|Cor|Espessura)' } | ForEach-Object { $_.cad })
    $refCad = (Lista $atr | Where-Object { $_.tipo -like 'Refer*' } | Select-Object -First 1).cad
    $faltando = @(); $semFab = @()
    if ($fab.pai -and $refCad) {
        $faltando = Get-Rows $base @"
SELECT pp.produto_id id,pp.produto_codigo cod,pp.produto_descricao des,pp.produto_wizardcodigo wiz,COUNT(DISTINCT ep.proestilo_id) nest,
 STRING_AGG(CAST(ep.proestilo_id AS varchar(10)),',') estilos
FROM PRODUTO pp JOIN PRODUTOESTILOPRODUTO ep ON ep.produto_id=pp.produto_id
WHERE ISNULL(pp.produto_inativo,0)=0
 AND EXISTS (SELECT 1 FROM PRODUTO c JOIN PRODUTOATRIBUTOVALOR v ON v.produto_id=c.produto_idfab AND v.atributocad_id=$refCad WHERE c.produto_idpai=pp.produto_id AND ISNULL(c.produto_inativo,0)=0)
 AND NOT EXISTS (SELECT 1 FROM PRODUTO c WHERE c.produto_idpai=pp.produto_id AND c.produto_idfab=$f AND ISNULL(c.produto_inativo,0)=0)
GROUP BY pp.produto_id,pp.produto_codigo,pp.produto_descricao,pp.produto_wizardcodigo
ORDER BY pp.produto_codigo
"@
    }
    $emps = Ids $chapas 'emp'; if ($emps -eq '0') { $emps = Ids $lig 'emp' }
    if ($cads.Count -ge 2) {
        $semFab = Get-Rows $base @"
SELECT c.produto_id id,c.produto_codigo cod,c.produto_descricao des,c.produto_idfab fab,pp.produto_codigo paicod
FROM PRODUTO c JOIN PRODUTO pp ON pp.produto_id=c.produto_idpai
WHERE c.empresa_id IN ($emps) AND ISNULL(c.produto_inativo,0)=0 AND (c.produto_idfab IS NULL OR c.produto_idfab<>$f) AND c.produto_id<>$f
 AND (SELECT COUNT(DISTINCT v.atributocad_id) FROM PRODUTOATRIBUTOVALOR v WHERE v.produto_id=c.produto_id AND v.atributocad_id IN ($($cads -join ','))) = $($cads.Count)
 AND EXISTS (SELECT 1 FROM PRODUTOESTILOPRODUTO ep WHERE ep.produto_id=pp.produto_id)
"@
    }

    $P = @{ sym = @(); chapa = @(); fab = @(); acabado = @(); estilo = @(); layer = @(); projeto = @() }
    if (-not $fab.pai) { $P.sym += Problema 'erro' 'Produto de fabricação sem pai SYM' 'O produto de fabricação não está debaixo de nenhum produto SYM.' 'CPT003 → Grupo → campo Produto Fabricação' }
    $outrosFab = @(Lista $lig | Where-Object { $_.gfab -and $_.gfab -ne $fab.pai } | Select-Object -ExpandProperty grupo -Unique)
    if ($outrosFab.Count) { $P.sym += Problema 'aviso' 'Grupo com outro Produto Fabricação' ("Grupos: " + ($outrosFab -join ', ') + ". Os produtos desses grupos estão ligados a este vidro, mas o grupo aponta outro pai de fabricação (normal em laminado). Só é problema se for chapa ou acabado comum.") 'CPT003 → Grupo → campo Produto Fabricação' }

    $chapasAtivas = @($chapas | Where-Object { $_.ina -eq 0 })
    if ($chapas.Count -eq 0) { $P.chapa += Problema 'erro' 'Nenhuma chapa ligada' 'Não existe chapa (Matéria-Prima) com essa Referência + Cor + Espessura.' 'CPT001 → Produto → grupo de Chaparia → criar a variação com Ref/Cor/Esp' }
    elseif ($chapasAtivas.Count -eq 0) { $P.chapa += Problema 'erro' 'Todas as chapas estão inativas' "Há $($chapas.Count) chapa(s), todas inativas. Sem chapa ativa o produto de fabricação também fica inativo." 'CPT001 → chapa → aba Estoque → reativar a variação' }

    $sigChapa = @(Lista $assin | Where-Object { $chapas.gid -contains $_.gid } | Select-Object -ExpandProperty lig -Unique)
    foreach ($a in Lista $assin) {
        if ($sigChapa.Count -and $sigChapa -notcontains $a.lig) {
            $P.chapa += Problema 'aviso' "Ligação diferente no grupo $($a.grupo)" "Chapas usam $($sigChapa -join ' / '); esse grupo usa $($a.lig)." 'CPT003 → Grupo → seção Atributos → coluna Ligação (marcar os mesmos das chapas)'
        }
    }

    if ($fab.ina -eq 1) { $P.fab += Problema 'erro' 'Produto de fabricação inativo' 'Fica inativo sozinho quando nenhuma chapa ativa está ligada.' 'Ativar uma chapa ligada a ele (CPT001 → chapa)' }
    $espA = Lista $atr | Where-Object { $_.tipo -eq 'Espessura' } | Select-Object -First 1
    if (-not $espA) { $P.fab += Problema 'erro' 'Sem atributo Espessura' 'Espessura é obrigatória no vidro.' 'CPT001 → aba Estoque → coluna Espessura' }
    elseif (-not $espA.valor1 -or [double]$espA.valor1 -eq 0) { $P.fab += Problema 'aviso' 'Valor 1 da Espessura vazio' "A espessura $($espA.des) está sem Valor 1. O peso sai zerado no pedido, expedição e otimização." 'CPT002 → Atributo ESPESSURA → Valores → campo Valor 1' }
    foreach ($t in 'Refer', 'Cor') { if (-not (Lista $atr | Where-Object { $_.tipo -like "$t*" })) { $P.fab += Problema 'aviso' "Sem atributo $t" "O produto de fabricação não tem $t. Só é normal se a Regra marca 'Produto sem $($t.ToLower())'." 'CPT008 → Regra → Outros' } }
    if ($fab.cod.Length -ge 20) { $P.fab += Problema 'aviso' 'Código no limite de 20 caracteres' "Código '$($fab.cod)' tem $($fab.cod.Length) caracteres; pode ter sido cortado e colidir com outro." 'CPT002 → Valores → Código produto (usar códigos curtos)' }

    if ($acab.Count -eq 0) { $P.acabado += Problema 'erro' 'Nenhum vidro acabado ligado' 'Nenhum produto de engenharia está ligado a esse produto de fabricação.' 'CPT001 → pai de engenharia → aba Estoque → criar o filho com Ref/Cor/Esp' }
    $falt = @(Lista $faltando)
    if ($falt.Count) { $P.acabado += Problema 'aviso' "$($falt.Count) pai(s) não vendem esse vidro" ("Estão em estilos, mas não têm filho $($fab.des): " + (@($falt | ForEach-Object { $_.cod }) -join ', ') + ". Não quebra a ligação; só dá 'As especificações não correspondem a um produto cadastrado' se um projeto cair nesse estilo com esse vidro.") "CPT001 → pai → aba Estoque/Wizard → criar a variação (só se esse vidro deve sair nele)" }
    $sf = @(Lista $semFab)
    if ($sf.Count) { $ex = @($sf | Select-Object -First 8 | ForEach-Object { "$($_.cod) ($($_.paicod))" }) -join ', '; $P.acabado += Problema 'aviso' "$($sf.Count) filho(s) com Fabricação vazia" "Mesma Ref/Cor/Esp, mas sem ligação: $ex$(if ($sf.Count -gt 8) { '…' }). Comum quando a chapa foi cadastrada depois do acabado." 'CPT001 → pai → gravar o produto de novo' }
    $dups = @($acab + $outros | Where-Object { $_.dup -gt 1 } | Sort-Object cod -Unique)
    if ($dups.Count) { $ex = @($dups | Select-Object -First 8 | ForEach-Object { "$($_.cod) ($($_.dup)x)" }) -join ', '; $P.acabado += Problema 'aviso' "$($dups.Count) código(s) duplicado(s) na mesma empresa" "$ex$(if ($dups.Count -gt 8) { '…' }). Pode ser clone esquecido." 'CPT001 → filtrar o código → conferir e inativar o errado' }
    $semRot = @($acab | Where-Object { -not $_.rot } | ForEach-Object { $_.cod.Trim() } | Select-Object -Unique)
    if ($semRot.Count) { $P.acabado += Problema 'aviso' "$($semRot.Count) acabado(s) sem roteiro" ((@($semRot | Select-Object -First 10) -join ', ') + $(if ($semRot.Count -gt 10) { '…' }) + '. Sem roteiro a peça não passa pelos setores de produção.') 'CPT001 → pai → aba Produção → Roteiro' }
    $rotIna = @($acab | Where-Object { $_.rotina -eq 1 } | ForEach-Object { "$($_.cod.Trim()) ($($_.rotdes))" } | Select-Object -Unique)
    if ($rotIna.Count) { $P.acabado += Problema 'aviso' "$($rotIna.Count) acabado(s) com roteiro inativo" ($rotIna -join ', ') 'Produção → Roteiro → reativar ou trocar' }

    $semEmp = @(Lista (Get-Rows $base @"
SELECT RTRIM(x.produto_codigo) cod, RTRIM(pp.produto_codigo) paicod, STRING_AGG(CAST(fe.empresa_id AS varchar),',') falta
FROM PRODUTO x JOIN PRODUTO pp ON pp.produto_id=x.produto_idpai
JOIN PRODUTOESTOQUEEMPRESA fe ON fe.produto_id=$f
WHERE x.produto_idfab=$f AND x.produto_id<>$f AND ISNULL(x.produto_inativo,0)=0
 AND EXISTS(SELECT 1 FROM PRODUTOESTILOPRODUTO es WHERE es.produto_id=x.produto_idpai)
 AND NOT EXISTS(SELECT 1 FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=x.produto_id AND e.empresa_id=fe.empresa_id)
GROUP BY x.produto_codigo, pp.produto_codigo
"@))
    $semEmp += @(Lista (Get-Rows $base @"
SELECT RTRIM(pp.produto_codigo)+' [pai]' cod, RTRIM(pp.produto_descricao) paicod, STRING_AGG(CAST(fe.empresa_id AS varchar),',') falta
FROM PRODUTO pp JOIN PRODUTOESTOQUEEMPRESA fe ON fe.produto_id=$f
WHERE pp.produto_id IN (SELECT x.produto_idpai FROM PRODUTO x WHERE x.produto_idfab=$f AND x.produto_id<>$f AND ISNULL(x.produto_inativo,0)=0)
 AND EXISTS(SELECT 1 FROM PRODUTOESTILOPRODUTO es WHERE es.produto_id=pp.produto_id)
 AND NOT EXISTS(SELECT 1 FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=pp.produto_id AND e.empresa_id=fe.empresa_id)
GROUP BY pp.produto_codigo, pp.produto_descricao
"@))
    $semEmp = @($semEmp | Sort-Object { $_.cod -notlike '*[[]pai]*' })
    if ($semEmp.Count) { $ex = @($semEmp | Select-Object -First 10 | ForEach-Object { "$($_.cod) ($($_.paicod)) falta empresa $($_.falta)" }) -join '; '; $P.acabado += Problema 'erro' "$($semEmp.Count) item(ns) fora de alguma empresa (pai ou acabado)" ("O vidro existe na empresa, mas o pai ou o acabado não: " + $ex + ". No pedido dessa empresa dá 'As especificações não correspondem a um produto cadastrado' (caso ticket 71277, Simão, empresa 2).") 'CPT001 → produto acabado → aba Estoque → adicionar a empresa' }
    $paisSemEst = @(Lista $acab | Where-Object { $_.pai -and -not (Lista $est | Where-Object pai -eq $_.pai) } | Select-Object -ExpandProperty paicod -Unique)
    if ($paisSemEst.Count) { $P.estilo += Problema 'info' 'Acabados fora de estilo' ("Não estão em nenhum estilo: " + ($paisSemEst -join ', ') + ". Só vendem avulso, nunca saem de projeto.") 'CPJ008 → Estilo → incluir o pai, se precisar sair em projeto' }
    if ($acab.Count -and -not (Lista $est).Count) { $P.estilo += Problema 'erro' 'Nenhum estilo usa esses acabados' 'Sem estilo, nenhum projeto consegue escolher esse vidro.' 'CPJ008 → Estilo → incluir o pai de engenharia' }
    $dupPais = Get-Rows $base "SELECT produto_codigo cod,COUNT(*) n FROM PRODUTO WHERE produto_codigo IN (SELECT produto_codigo FROM PRODUTO WHERE produto_id IN ($pais)) AND produto_idpai IS NULL AND ISNULL(produto_inativo,0)=0 GROUP BY produto_codigo HAVING COUNT(*)>1"
    $dp = @(Lista $dupPais)
    if ($dp.Count) { $P.estilo += Problema 'info' "$($dp.Count) pai(s) com código repetido" ((@($dp | ForEach-Object { "$($_.cod.Trim()) ($($_.n)x)" } | Select-Object -First 12) -join ', ') + '. Só importa se um estilo apontar para o pai errado (caso FRMR).') 'CPJ008 → linhas do estilo → conferir o id do pai' }

    $estSemLay = @(Lista $est | Where-Object { $e = $_; -not (Lista $lay | Where-Object est -eq $e.id) } | ForEach-Object { "$($_.id) $($_.des)" } | Select-Object -Unique)
    if ($estSemLay.Count) { $P.layer += Problema 'info' 'Estilos sem layer' ($estSemLay -join ', ') 'CPJ003 → Layer → aba Estilos' }
    $layIna = @(Lista $lay | Where-Object { $_.ativo -eq 0 } | ForEach-Object { "$($_.id) $($_.des)" } | Select-Object -Unique)
    if ($layIna.Count) { $P.layer += Problema 'aviso' 'Layers inativos' ($layIna -join ', ') 'CPJ003 → Layer → Ativo' }
    if ((Lista $est).Count -and -not (Lista $lay).Count) { $P.layer += Problema 'erro' 'Nenhum layer' 'Os estilos não estão em nenhum layer.' 'CPJ003 → Layer → aba Estilos' }

    if ((Lista $est).Count -and -not (Lista $proj).Count) { $P.projeto += Problema 'info' 'Vidro órfão de projeto' 'Nenhuma peça de projeto ativo usa os estilos desse vidro. Normal se ele só vende avulso.' 'Projeto → Peças → Estilo (só se o vidro deve sair em projeto)' }

    [ordered]@{
        fab = $fab; atributos = Lista $atr; sym = $sym
        chapas = $chapas; acabados = $acab; outros = $outros; grupos = Lista $assin
        estilos = Lista $est; layers = Lista $lay; projetos = Lista $proj
        faltando = Lista $faltando; semFab = Lista $semFab; problemas = $P
    }
}

function Api-Projeto($base, [int]$f, [int]$pj) {
    $proj = (Get-Rows $base "SELECT produto_id id,produto_codigo cod,produto_descricao des FROM PRODUTO WHERE produto_id=$pj")[0]
    $pecas = Get-Rows $base @"
SELECT pc.pcppeca_id id,pc.pcppeca_sequencia seq,pc.proestilo_id est,e.proestilo_descricao estdes,pc.pcppeca_condicao cond,pc.pcppeca_largura L,pc.pcppeca_altura A,
 (SELECT STRING_AGG(CAST(l.layer_id AS varchar(10))+' · '+l.layer_descricao,' | ') FROM PRODUCAOLAYER l WHERE l.layer_id IN (SELECT pl.layer_id FROM PRODUTOPCPPECALAYER pl WHERE pl.pcppeca_id=pc.pcppeca_id UNION SELECT pc.layer_id)) layers
FROM PRODUTOPCPPECA pc LEFT JOIN PRODUTOESTILO e ON e.proestilo_id=pc.proestilo_id
WHERE pc.produto_id=$pj ORDER BY pc.pcppeca_sequencia
"@
    $eids = Ids $pecas 'est'
    $linhas = Get-Rows $base @"
SELECT ep.proestilo_id est,ep.proespro_id id,ep.proespro_posicao pos,ep.proespro_condicao cond,pp.produto_id pai,pp.produto_codigo paicod,pp.produto_descricao paides,
 fc.produto_codigo filho, fc.produto_id filhoid,
 (SELECT STRING_AGG(CAST(e.empresa_id AS varchar),',') FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=pp.produto_id) paiemp,
 (SELECT STRING_AGG(CAST(e.empresa_id AS varchar),',') FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=fc.produto_id) filhoemp
FROM PRODUTOESTILOPRODUTO ep JOIN PRODUTO pp ON pp.produto_id=ep.produto_id
OUTER APPLY (SELECT TOP 1 c.produto_id,c.produto_codigo FROM PRODUTO c WHERE c.produto_idpai=pp.produto_id AND c.produto_idfab=$f AND ISNULL(c.produto_inativo,0)=0 ORDER BY c.produto_id) fc
WHERE ep.proestilo_id IN ($eids) ORDER BY ep.proestilo_id,ep.proespro_posicao,ep.proespro_id
"@
    $cotas = Get-Rows $base @"
SELECT c.procota_id id,c.procota_tag tag,c.procota_descricao des,COALESCE(pc.pcpcota_padrao,c.procota_padrao) padrao,ISNULL(c.procota_simnao,0) simnao,1 pergunta,pc.pcpcota_condicao cond,pc.pcpcota_sequencia seq
FROM PRODUTOPCPCOTA pc JOIN PRODUCAOCOTA c ON c.procota_id=pc.procota_id WHERE pc.produto_id=$pj ORDER BY pc.pcpcota_sequencia
"@
    $vars = Get-Rows $base "SELECT pcpvar_tag tag,pcpvar_formula formula,pcpvar_seq seq FROM PRODUTOPCPVARIAVEL WHERE produto_id=$pj ORDER BY pcpvar_seq"
    [ordered]@{ projeto = $proj; pecas = Lista $pecas; linhas = Lista $linhas; cotas = Lista $cotas; vars = Lista $vars }
}

function Api-Diag($base) {
    (Get-Rows $base @"
SELECT (SELECT COUNT(*) FROM PRODUTO p JOIN PRODUTOGRUPO g ON g.grupo_id=p.grupo_id WHERE g.produtotipo_codigo='01' AND p.produto_idpai IS NOT NULL AND ISNULL(p.produto_inativo,0)=0) chapas,
 (SELECT COUNT(*) FROM PRODUTO p JOIN PRODUTOGRUPO g ON g.grupo_id=p.grupo_id WHERE g.produtotipo_codigo='01' AND p.produto_idpai IS NOT NULL AND p.produto_idfab IS NULL AND ISNULL(p.produto_inativo,0)=0) chapasSemFab,
 (SELECT COUNT(*) FROM PRODUTO WHERE produto_idfab IS NOT NULL) comFab,
 (SELECT COUNT(*) FROM PRODUTO) total
"@)[0]
}

$PastaPedidos = Join-Path $PSScriptRoot 'pedidos'
if (-not (Test-Path $PastaPedidos)) { New-Item -ItemType Directory $PastaPedidos | Out-Null }
function Ler-Corpo($ctx) { $r = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8); $r.ReadToEnd() }

function Responder($ctx, $status, $tipo, [byte[]]$bytes) {
    $ctx.Response.StatusCode = $status; $ctx.Response.ContentType = $tipo
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length); $ctx.Response.Close()
}
function Upd-Sql($tab, $id, $rows) {
    $o = "-- $tab ($(@($rows).Count))`r`n"
    foreach ($r in $rows) {
        $sets = foreach ($pr in $r.PSObject.Properties) { if ($pr.Name -eq $id) { continue }; $v = $pr.Value
            $s = if ($null -eq $v) { 'NULL' } elseif ($v -is [datetime]) { "'" + $v.ToString('yyyy-MM-ddTHH:mm:ss.fff') + "'" } elseif ($v -is [byte[]]) { '0x' + [BitConverter]::ToString($v).Replace('-', '') } elseif ($v -is [bool]) { [int]$v } elseif ($v -is [string]) { "N'" + ($v -replace "'", "''") + "'" } else { "$v".Replace(',', '.') }
            "[$($pr.Name)]=$s" }
        $o += "UPDATE $tab SET $($sets -join ',') WHERE $id=$($r.$id);`r`n" }
    $o
}
function Api-Backup($base, [int]$fab) {
    $ids = "SELECT $fab UNION SELECT produto_id FROM PRODUTO WHERE produto_idfab=$fab UNION SELECT produto_idpai FROM PRODUTO WHERE produto_idfab=$fab AND produto_idpai IS NOT NULL"
    $t = "-- BACKUP painel base=$base fab=$fab $(Get-Date -Format s) (restaura por UPDATE)`r`n"
    $t += Upd-Sql 'PRODUTO' 'produto_id' (Get-Rows $base "SELECT * FROM PRODUTO WHERE produto_id IN ($ids)")
    $t += Upd-Sql 'PRODUTOESTILOPRODUTO' 'proespro_id' (Get-Rows $base "SELECT * FROM PRODUTOESTILOPRODUTO WHERE produto_id IN ($ids)")
    $dir = Join-Path $PSScriptRoot 'backups'; $arq = Join-Path $dir "painel_$($base)_$($fab)_$(Get-Date -Format yyyyMMdd_HHmmss).sql"
    [IO.File]::WriteAllText($arq, $t, (New-Object Text.UTF8Encoding $false))
    [pscustomobject]@{ arquivo = $arq; kb = [math]::Round((Get-Item $arq).Length / 1KB) }
}
function Api-Empresas($base, [int]$f) {
    $emp = @(Lista (Get-Rows $base "SELECT DISTINCT empresa_id id FROM PRODUTOESTOQUEEMPRESA WHERE produto_id=$f ORDER BY empresa_id"))
    $rows = Get-Rows $base @"
WITH fil AS (SELECT x.produto_id, x.produto_idpai FROM PRODUTO x WHERE x.produto_idfab=$f AND x.produto_id<>$f AND ISNULL(x.produto_inativo,0)=0
  AND EXISTS(SELECT 1 FROM PRODUTOESTILOPRODUTO es WHERE es.produto_id=x.produto_idpai)),
ids AS (SELECT $f id,'fab' papel UNION SELECT DISTINCT produto_idpai,'pai' FROM fil UNION SELECT produto_id,'filho' FROM fil)
SELECT i.id, i.papel, RTRIM(p.produto_codigo) cod, RTRIM(p.produto_descricao) des, RTRIM(pp.produto_codigo) paicod,
 (SELECT STRING_AGG(CAST(e.empresa_id AS varchar),',') FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=i.id) emps
FROM ids i JOIN PRODUTO p ON p.produto_id=i.id LEFT JOIN PRODUTO pp ON pp.produto_id=p.produto_idpai
ORDER BY CASE i.papel WHEN 'fab' THEN 0 WHEN 'pai' THEN 1 ELSE 2 END, COALESCE(RTRIM(pp.produto_codigo),RTRIM(p.produto_codigo)), p.produto_codigo
"@
    [ordered]@{ empresas = @($emp | ForEach-Object { $_.id }); itens = Lista $rows }
}
function Api-Busca($base, [string]$t) {
    $t = ($t -replace "[^\w\s\-\.\+/]", '').Trim(); if ($t.Length -lt 2) { return @() }
    Get-Rows $base @"
SELECT TOP 40 p.produto_id id, RTRIM(p.produto_codigo) cod, RTRIM(p.produto_descricao) des, ISNULL(p.produto_inativo,0) ina,
 RTRIM(g.grupo_descricao) grupo, g.produtotipo_codigo tipo, RTRIM(pp.produto_codigo) paicod, RTRIM(f.produto_codigo) fabcod, f.produto_id fabid,
 (SELECT STRING_AGG(CAST(e.empresa_id AS varchar),',') FROM PRODUTOESTOQUEEMPRESA e WHERE e.produto_id=p.produto_id) emps,
 (SELECT STRING_AGG(CAST(es.proestilo_id AS varchar)+' '+RTRIM(es.proestilo_descricao),' | ') FROM PRODUTOESTILO es WHERE es.proestilo_id IN (SELECT ep.proestilo_id FROM PRODUTOESTILOPRODUTO ep WHERE ep.produto_id IN (p.produto_id, p.produto_idpai))) estilos,
 (SELECT COUNT(DISTINCT pc.produto_id) FROM PRODUTOPCPPECA pc WHERE pc.proestilo_id IN (SELECT ep.proestilo_id FROM PRODUTOESTILOPRODUTO ep WHERE ep.produto_id IN (p.produto_id, p.produto_idpai))) projetos
FROM PRODUTO p LEFT JOIN PRODUTOGRUPO g ON g.grupo_id=p.grupo_id LEFT JOIN PRODUTO pp ON pp.produto_id=p.produto_idpai LEFT JOIN PRODUTO f ON f.produto_id=p.produto_idfab
WHERE p.produto_codigo LIKE '%$t%' OR p.produto_descricao LIKE '%$t%'
ORDER BY CASE WHEN RTRIM(p.produto_codigo)='$t' THEN 0 WHEN p.produto_codigo LIKE '$t%' THEN 1 ELSE 2 END, ISNULL(p.produto_inativo,0), p.produto_codigo
"@
}
function Api-Licenca($base) {
    $emp = Get-Rows $base "SELECT empresa_id id, RTRIM(empresa_nomefantasia) nome, RTRIM(empresa_sigla) sigla, ISNULL(empresa_inativa,0) ina, ISNULL(empresa_homologacao,0) homolog, ISNULL(empresa_fabrica,0) fabrica, ISNULL(empresa_distribuidora,0) distrib, ISNULL(empresa_atacado,0) atacado, ISNULL(empresa_producaolocal,0) prodlocal FROM EMPRESA ORDER BY empresa_id"
    $mod = Get-Rows $base "SELECT m.modulo_id id, RTRIM(m.modulo_descricao) des, m.modulo_idPai pai, (SELECT STRING_AGG(CAST(e.empresa_id AS varchar),',') FROM EMPRESASYMMODULOMENU e WHERE e.modulo_id=m.modulo_id AND ISNULL(e.empresamodulomenu_servicohabilitado,0)=1) emps FROM SYMMODULO m ORDER BY ISNULL(m.modulo_idPai,m.modulo_id), m.modulo_id"
    $usu = (Get-Rows $base "SELECT SUM(CASE WHEN ISNULL(usuario_inativo,0)=0 THEN 1 ELSE 0 END) ativos, SUM(CASE WHEN ISNULL(usuario_inativo,0)=1 THEN 1 ELSE 0 END) inativos, SUM(CASE WHEN ISNULL(usuario_master,0)=1 AND ISNULL(usuario_inativo,0)=0 THEN 1 ELSE 0 END) master, SUM(CASE WHEN ISNULL(usuario_ecommerce,0)=1 AND ISNULL(usuario_inativo,0)=0 THEN 1 ELSE 0 END) ecommerce FROM USUARIO")[0]
    [ordered]@{ empresas = Lista $emp; modulos = Lista $mod; usuarios = $usu }
}
function Json($ctx, $obj, $status = 200) { $s = if ($null -eq $obj) { '[]' } else { ConvertTo-Json -InputObject $obj -Depth 8 -Compress }; if (-not $s) { $s = '[]' }; Responder $ctx $status 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($s)) }

$authOk = '-'
for (; $Porta -lt 8120; $Porta++) {
    $l = New-Object System.Net.HttpListener; $l.Prefixes.Add("http://localhost:$Porta/")
    try { $l.Start(); break } catch { $l.Close() }
}
Write-Host "Painel de Ligações: http://localhost:$Porta  (Ctrl+C para parar)"
if(-not $env:PAINEL_SEMABRIR){Start-Process "http://localhost:$Porta"}
try {
    while ($l.IsListening) {
        $ctx = $l.GetContext()
        $u = $ctx.Request.Url; $q = $ctx.Request.QueryString
        $admin = $ctx.Request.IsLocal
        if (-not $admin -and $ctx.Request.Headers['Authorization'] -ne $authOk) {
            $ctx.Response.AddHeader('WWW-Authenticate', 'Basic realm="Painel SYM"'); Responder $ctx 401 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('Senha necessaria')); continue }
        try {
            if (-not $admin -and $u.AbsolutePath -in '/api/corrigir', '/api/backup') { Json $ctx @{ erro = 'Somente o administrador pode corrigir ou fazer backup.' } 403; continue }
            switch ($u.AbsolutePath) {
                '/api/quem' { $tem = $true; try { [void](Get-Cred $null) } catch { $tem = $false }; Json $ctx @{ admin = [bool]$admin; login = $tem } }
                '/api/login' { $j = Ler-Corpo $ctx | ConvertFrom-Json; New-Item -ItemType Directory -Force $Cfg | Out-Null; New-Object PSCredential($j.u, (ConvertTo-SecureString $j.p -AsPlainText -Force)) | Export-Clixml $(if ($j.base) { Join-Path $Cfg "cred_$($j.base).xml" } else { $credPadrao }); Json $ctx @{ ok = $true } }
                '/' { Responder $ctx 200 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes("$PSScriptRoot\index.html")) }
                '/api/bases' { Json $ctx @($Bases.Keys | ForEach-Object { [pscustomobject]@{ id = $_; nome = $Bases[$_].Nome } }) }
                '/api/vidros' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Lista (Api-Vidros $q['base'])) }
                '/api/cadeia' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Cadeia $q['base'] ([int]$q['fab'])) }
                '/api/projeto' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Projeto $q['base'] ([int]$q['fab']) ([int]$q['proj'])) }
                '/api/backup' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Backup $q['base'] ([int]$q['fab'])) }
                '/api/empresas' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Empresas $q['base'] ([int]$q['fab'])) }
                '/api/busca' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Lista (Api-Busca $q['base'] $q['q'])) }
                '/api/licenca' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Licenca $q['base']) }
                '/api/diag' { if (-not $Bases.Contains($q['base'])) { throw 'Base desconhecida' }; Json $ctx (Api-Diag $q['base']) }
                '/api/corrigir' {
                    $b = Ler-Corpo $ctx | ConvertFrom-Json
                    if (-not $Bases.Contains($b.base)) { throw 'Base desconhecida' }
                    $id = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
                    $obj = [ordered]@{ id = $id; base = $b.base; baseNome = $Bases[$b.base].Nome; vidro = $b.vidro; pedido = $b.pedido; status = 'novo'; criado = (Get-Date -Format 's'); resumo = '' }
                    [IO.File]::WriteAllText((Join-Path $PastaPedidos "$id.json"), (ConvertTo-Json $obj -Compress), (New-Object Text.UTF8Encoding $false))
                    if (Get-Command claude -EA 0) { Start-Process cmd -ArgumentList '/k', "claude `"/painel $id`"" -WorkingDirectory $PSScriptRoot }
                    Write-Host "Pedido de correção $id criado" -ForegroundColor Yellow
                    Json $ctx $obj
                }
                '/api/pedido' {
                    $id = $q['id'] -replace '[^\w\-]', ''
                    $f = Join-Path $PastaPedidos "$id.json"
                    if (-not (Test-Path $f)) { throw 'Pedido não encontrado' }
                    Responder $ctx 200 'application/json; charset=utf-8' ([IO.File]::ReadAllBytes($f))
                }
                default { Responder $ctx 404 'text/plain' ([Text.Encoding]::UTF8.GetBytes('404')) }
            }
        } catch {
            Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red
            try { Json $ctx @{ erro = $_.Exception.Message } 500 } catch {}
        }
    }
} finally { $l.Stop() }
