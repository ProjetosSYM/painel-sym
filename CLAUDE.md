# Painel SYM — regras para o Claude

Este é o Painel de Ligações do SYM (produto → fabricação → estilo → projeto). Roda local em http://localhost:8099 (ou a próxima porta livre).

## Fila de pedidos
- Pedidos do botão "Corrigir com Claude" ficam em `pedidos\*.json` (status: novo → analisando → aguardando_ok → feito).
- Para atender: use a skill `/painel`.

## Regras fixas
- Todas as bases são de PRODUÇÃO. Nunca gravar sem ok explícito do usuário no chat.
- Antes de gravar: backup em `backups\` (SQL que restaura). Depois: reler e mostrar os valores gravados.
- Credenciais SQL ficam em `%APPDATA%\PainelSYM\cred*.xml` (DPAPI). Nunca pedir senha nem copiar para fora.
- Bases e servidores: `bases.json`.
- Respostas curtas, em português simples. Citar itens por código do produto, não pelo id interno quando possível.
