# Resumo geral sem repetir a leitura

O comando `stats` deve manter o JSON atual, sem procurar cada livro novamente
pelo ID ou recalcular as páginas diárias de cada livro para obter o total.
Cada livro contribui uma vez ao resumo, mantendo a validação inicial.
A ordem por progresso, o desempate por ID, as sequências e as datas não mudam.
O comando continua somente leitura. Livros sem sessão e dias com zero avanço
continuam distintos.

Verificar a agregação com múltiplos livros, sessões sem avanço e entrada
inválida. Comparar o JSON com o resultado anterior em um diário fictício
com milhares de livros.
