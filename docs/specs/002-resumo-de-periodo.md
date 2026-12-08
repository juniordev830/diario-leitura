# Calcular o resumo de período sem repetir histórico

O comando `period` mostra totais por dia e por livro. Ambos podem usar os
mesmos totais diários calculados uma vez para cada livro.

- Calcula o histórico diário no máximo uma vez por livro, para os dois resumos.
- O intervalo é inclusivo. A primeira sessão dentro dele usa o avanço desde
  a sessão anterior, mesmo se a sessão anterior estiver fora do intervalo.
- Mantém livros sem leitura no período, dias registrados com zero páginas e
  a ordenação/estrutura do JSON. A média divide pelas datas do calendário.
- A consulta não altera o arquivo do diário; dados fictícios na verificação.

Verificação: suíte Minitest e `ruby bin/diario.rb period ...`.
