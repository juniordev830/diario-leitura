# Origem existente na exportação

A exportação CSV ou JSON exige o arquivo de origem já existente.
Origem ausente retorna status 2 e diagnóstico, sem saída padrão
nem criação ou alteração do destino. Usar o caminho correto permite
exportar normalmente, inclusive se o diário salvo estiver vazio.

A regra não muda a consulta inicial de um diário ainda não criado,
a criação por comando de escrita ou a proteção de destinos existentes.
