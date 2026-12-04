---
name: painel
description: Atende a fila de pedidos do Painel SYM (pedidos\*.json). Usar quando o usuário disser /painel, "atende o painel", "tem pedido no painel" ou similar.
---

1. Se veio um id (ex.: /painel 20261204-150644-653), atender só esse pedido. Senão, listar `pedidos\*.json` com status `novo`; nenhum → avisar e parar.
2. Para cada pedido: marcar `analisando`; ler base e produto do JSON.
3. Investigar só por SQL (leitura), usando a conexão de `bases.json` + `%APPDATA%\PainelSYM\cred.xml` (Import-Clixml).
4. Explicar a causa em até 3 linhas e o que vai mudar (tabela, campo, ANTES → DEPOIS). Marcar `aguardando_ok` e perguntar.
5. Só com "ok" do usuário: backup em `backups\` (SQL de rollback) → gravar dentro de transação → reler e mostrar os valores.
6. Marcar `feito` com um resumo de 1 linha no JSON.
