# 001: páginas lidas por semana

## Objetivo

Consultar o progresso semanal em todos os livros, sem divulgar notas
nem alterar os registros.

## Aceitação

- O comando `weekly` agrega as páginas pela diferença entre sessões.
  Cada chave do JSON é a segunda-feira de uma semana.
- Duas datas opcionais recortam as sessões de forma inclusiva antes
  de agrupar. As semanas nas extremidades podem ser parciais.
- Funciona na virada de ano. Diário vazio resulta em objeto vazio.
- Data inválida, ordem invertida ou só uma data resulta em erro, sem
  alterar ou criar o arquivo do diário. Testar biblioteca e terminal.
