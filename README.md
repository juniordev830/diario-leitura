# Diário de Leitura

**Navegação** · [Aplicação Ruby no terminal](#aplicação-ruby-no-terminal) · [Biblioteca Ruby e exemplos](#biblioteca-ruby-e-exemplos) · [Código e estudo](docs/ENGENHARIA_REVERSA.md)

## Aplicação Ruby no terminal

Versão **0.1.1** — aplicação de terminal em **Ruby**, sem dependências externas de produção, para acompanhar livros, sessões, metas, anotações e estatísticas. Os dados ficam em um arquivo JSON local.

### Requisitos

- Ruby 3.2 ou superior (CI: 3.2, 3.3 e 3.4).
- Permissão de leitura/escrita no diretório escolhido.
- Nenhuma conta, API, banco de dados ou serviço em nuvem.

### Primeiro uso

```bash
ruby bin/diario.rb add leitura.json livro-1 "Livro demonstrativo" 120
ruby bin/diario.rb read leitura.json livro-1 2026-11-08 30 "Primeiro capitulo"
ruby bin/diario.rb read leitura.json livro-1 2026-11-09 50 "Segundo capitulo"
ruby bin/diario.rb summary leitura.json
ruby bin/diario.rb stats leitura.json
ruby bin/diario.rb book leitura.json livro-1
ruby bin/diario.rb book leitura.json livro-1 --as-of 2026-11-08
```

Cada sessão registra a **página acumulada** alcançada, não a quantidade de páginas da sessão. O relatório calcula a diferença em relação à sessão anterior, evitando contar páginas duas vezes.

### Catálogo, metas e histórico

```bash
ruby bin/diario.rb list leitura.json
ruby bin/diario.rb search leitura.json "livro"
ruby bin/diario.rb rename leitura.json livro-1 "Novo título"
ruby bin/diario.rb tag leitura.json livro-1 "estudo,tecnologia"
ruby bin/diario.rb search leitura.json "livro" --tag estudo --status reading
ruby bin/diario.rb goal leitura.json livro-1 15
ruby bin/diario.rb goal-report leitura.json livro-1 2026-11-09
ruby bin/diario.rb estimate leitura.json livro-1 2026-11-09
ruby bin/diario.rb history leitura.json livro-1
ruby bin/diario.rb notes leitura.json "capitulo"
ruby bin/diario.rb undo leitura.json livro-1
```

Para consultar o histórico no terminal sem criar um arquivo exportado, use
`ruby bin/diario.rb history leitura.json livro-1 --from 2026-11-01 --to 2026-11-30`.
O ID e cada limite são opcionais; as datas são inclusivas. As páginas lidas
em cada sessão descontam a posição anterior, inclusive quando ela está
fora do período consultado.

A busca por anotações também aceita limites inclusivos e opcionais:
`ruby bin/diario.rb notes leitura.json "capitulo" livro-1 --from 2026-11-01 --to 2026-11-30`.
A consulta preserva o índice original de cada sessão e não altera o diário.

- Identificadores: 1 a 50 caracteres minúsculos, números e hífens.
- Títulos: 1 a 200 caracteres; livros: 1 a 100.000 páginas.
- Datas: ISO 8601 estrito (`AAAA-MM-DD`); sessões não podem retroceder na data ou página.
- Notas: até 2.000 caracteres; até 20 etiquetas por livro.
- `tag` substitui as etiquetas do livro. Separe-as com vírgulas, sem itens vazios (como `estudo,`). Para limpar todas, use `ruby bin/diario.rb tag leitura.json livro-1 ""`.
- A busca combina texto, etiqueta e estado (`unread`, `reading` ou `finished`). Passe `""` no lugar do texto para usar apenas os filtros.
- Metas: 1 a 1.000 páginas/dia; `goal ... off` remove a meta.
- `undo` remove **somente a última sessão** e restaura o progresso anterior.
- Remoção permanente exige `ruby bin/diario.rb remove leitura.json livro-1 CONFIRM`. Faça backup antes.

### Análises

```bash
ruby bin/diario.rb stats leitura.json
ruby bin/diario.rb period leitura.json 2026-11-01 2026-11-30
ruby bin/diario.rb streak leitura.json
ruby bin/diario.rb streak leitura.json 2026-11-01 2026-11-30
ruby bin/diario.rb monthly leitura.json
ruby bin/diario.rb monthly leitura.json 2026-10-15 2026-11-10
ruby bin/diario.rb monthly leitura.json --book livro-1 --from 2026-11-01
```

O sistema oferece totais de páginas, livros iniciados/concluídos, dias ativos, sequência de dias com leitura, histórico por livro, progresso percentual e média de páginas por dia ativo. A estimativa de conclusão usa a meta diária configurada ou a média dos últimos 30 dias, arredondando apenas frações de dia para cima; sem atividade recente, retorna uma previsão indisponível em vez de inventar uma data. O progresso é calculado até a data informada em `estimate`, sem contar sessões posteriores. A meta usada é a configurada atualmente; o diário não registra alterações históricas de meta.

Use `book arquivo ID --as-of AAAA-MM-DD` para consultar o progresso até
a data indicada, inclusive. O relatório ignora sessões posteriores e mostra
o título, as etiquetas e a meta atuais, pois o diário não guarda o histórico
desses campos. Sem a opção, `book` usa todas as sessões.

O comando `streak` mede a maior e a última sequência de dias com páginas
lidas. Com duas datas, calcula essas sequências apenas dentro do
recorte inclusivo. Sem datas, usa todo o histórico. A consulta não altera o diário.

O comando `monthly` soma páginas por mês. Sem datas, usa todo o histórico.
Ao informar as duas datas, o período é inclusivo e os meses nas pontas
mostram apenas as páginas lidas dentro do recorte. Use `--book ID` para somar
apenas um livro. As opções `--from` e `--to` são independentes e inclusivas.
Não combine as opções com datas posicionais. A consulta não altera o diário.

O comando `period` usa datas inclusivas e mantém os subtotais por livro,
inclusive livros sem leitura no recorte. Consulte os
[critérios do resumo de período](docs/specs/002-resumo-de-periodo.md).

### Exportação e backup

```bash
ruby bin/diario.rb export leitura.json csv books relatorio-livros.csv
ruby bin/diario.rb export leitura.json csv sessions sessoes.csv livro-1
ruby bin/diario.rb export leitura.json json daily dias.json
ruby bin/diario.rb backup leitura.json leitura-backup.json
```

Para exportar apenas um período de sessões ou de totais diários, use
`--from AAAA-MM-DD` e/ou `--to AAAA-MM-DD` em CSV ou JSON. As datas são
inclusivas, a página alcançada antes do recorte continua sendo usada para
calcular a diferença, e o ID opcional de livro continua disponível em `sessions`.

Para compartilhar sessões sem o texto das anotações, adicione `--no-notes`
ao exportar `sessions` em CSV ou JSON. A coluna ou chave `note` é omitida;
as datas, IDs e páginas permanecem. A opção aceita os mesmos filtros por
livro e período e não altera o diário original.

```bash
ruby bin/diario.rb export leitura.json csv sessions novembro.csv livro-1 --from 2026-11-01 --to 2026-11-30
```

A exportação CSV inclui cabeçalhos e neutraliza marcadores de fórmula, inclusive após BOM ou espaços Unicode e variantes de largura inteira. A mitigação não garante todos os importadores; importe campos não confiáveis como texto. Arquivos de exportação e backup **nunca sobrescrevem** destinos existentes. O backup valida o diário antes de copiar seus bytes, preservando a formatação e o tamanho do original. Não utilize o mesmo caminho para origem e destino.

### Persistência e segurança

- JSON com UTF-8 estrito validado ao carregar e antes de salvar; erros não alteram o arquivo original.
- Gravação em arquivo temporário no mesmo diretório, com `fsync` e renomeação atômica.
- Operações de escrita usam uma trava de arquivo (`.lock`) para reduzir perda de dados em processos simultâneos que usam este aplicativo.
- Arquivos novos são privados (`0600` em sistemas POSIX); links simbólicos no componente final, arquivos especiais e travas não regulares são rejeitados. Use diretórios privados e confiáveis; não há proteção contra alterações hostis nos diretórios-pai.
- Tamanho máximo de 10 MiB por arquivo JSON; a aplicação não realiza sincronização remota.

**Limites:** não é um serviço web, não implementa autenticação, criptografia, edição de sessões antigas ou sincronização entre máquinas. O arquivo de trava pode permanecer após o encerramento; isso é esperado. Não edite o JSON manualmente enquanto a aplicação estiver em uso.

### Testes

```bash
ruby -Itest -e 'Dir["test/test_*.rb"].sort.each { |file| require File.expand_path(file) }'
```

A suíte Minitest cobre validação, histórico, metas, relatórios, persistência, backups, concorrência, CSV e comandos de terminal. O GitHub Actions executa os testes em Ruby 3.2, 3.3 e 3.4.

### Critérios de aceitação

1. Registrar duas sessões deve atualizar a página acumulada sem ultrapassar o total.
2. Falhas de validação não podem sobrescrever os dados anteriores.
3. Operações concorrentes realizadas pelo aplicativo não devem perder alterações.
4. Relatórios devem usar diferenças reais entre sessões, não somar páginas acumuladas.
5. Exportações e backups não podem sobrescrever arquivos existentes.

## Biblioteca Ruby e exemplos

Biblioteca local em Ruby para registrar livros, metas, sessões de leitura e notas. O núcleo e a demonstração estão implementados; Rails, interface web e SQLite continuam planejados.

### Recursos implementados

- Cadastro de livros com identificador único, total de páginas e meta.
- Registro de sessões com data, páginas lidas e nota opcional.
- Consulta de progresso, percentual, meta atingida e notas.
- Exportação e restauração de backup JSON versionado.
- Validação de datas, páginas, identificadores e estrutura do backup.

### Executar e testar

Requer Ruby; o GitHub Actions valida o projeto com Ruby 3.3.

```bash
ruby bin/demo.rb
ruby -Itest test/reading_journal_test.rb
```

A demonstração usa um livro fictício de 120 páginas e registra sessões de 20 e 40 páginas. O resultado mostra 60 páginas lidas, 50% de progresso e a meta de 60 páginas atingida.

### Usar a biblioteca

```ruby
require_relative 'lib/reading_journal'

journal = ReadingJournal.new
journal.add_book(id: 'livro', title: 'Livro fictício', total_pages: 120, goal_pages: 60)
journal.record(id: 'livro', date: '2026-11-10', pages: 20, note: 'Introdução')
puts journal.progress('livro')
backup = journal.to_json
restored = ReadingJournal.from_json(backup)
```

Cada sessão acrescenta páginas ao progresso. O total acumulado não pode exceder o tamanho do livro. A meta omitida usa o total de páginas.

O retorno de `add_book` é uma cópia congelada: alterações devem passar pelos métodos da biblioteca. Textos armazenados não compartilham referências mutáveis com entradas ou resultados de consultas. Backups com sessões que não sejam objetos são rejeitados com `ArgumentError`.

### Limites

Os dados ficam em memória; a exportação retorna uma string JSON e não grava um arquivo automaticamente. Não há autenticação, sincronização, banco de dados ou interface web. Use dados fictícios nos exemplos e mantenha backups pessoais fora do repositório.

O roteiro histórico está em [docs/PRIMEIRO_INCREMENTO.md](docs/PRIMEIRO_INCREMENTO.md). Recursos futuros ali descritos não representam funcionalidades já entregues.

A biblioteca `ReadingJournal` mantém as sessões em ordem cronológica, inclusive durante a importação de backups, e estabelece limites de 10.000 livros e 100.000 sessões por livro. O núcleo `ReadingDiary` aplica os mesmos limites de catálogo e histórico e rejeita estados malformados.

## Arquitetura e fluxo de dados

<!-- mapa-arquitetura: referencia-2026-12-17 -->
```mermaid
flowchart TD
    subgraph MAPA["Fluxo do projeto"]
        subgraph entrada["TERMINAL"]
            entry("Comando do diário<br/>bin/diario.rb")
            cli("Interface de comandos<br/>cli.rb")
            entry -->|"inicia"| cli
        end
        subgraph core["REGRAS E RELATÓRIOS"]
            catalog("Catálogo e sessões<br/>catalog.rb")
            analytics("Relatórios e progresso<br/>analytics.rb")
        end
        subgraph files["ARQUIVOS LOCAIS"]
            storage("Validação UTF-8 e gravação atômica sob bloqueio<br/>storage.rb")
            diary[("Diário em JSON")]
            export("Exportação e backup<br/>export.rb")
            storage -->|"lê e substitui o diário"| diary
        end
        subgraph demo["DEMONSTRAÇÃO INDEPENDENTE"]
            sample("Exemplo executável<br/>bin/demo.rb")
            journal("Biblioteca em memória<br/>reading_journal.rb")
            sample -->|"usa"| journal
        end
        cli -->|"valida e altera"| catalog
        cli -->|"consulta"| analytics
        cli -->|"lê ou abre transação"| storage
        cli -->|"exporta ou copia"| export
        export -->|"usa funções de relatório"| analytics
    end

    classDef blue fill:#f0f4ff,stroke:#5975a2,color:#17243b
    classDef green fill:#effbf4,stroke:#537b66,color:#17243b
    classDef peach fill:#fff6eb,stroke:#95664c,color:#17243b
    classDef rose fill:#fff1f7,stroke:#975d80,color:#17243b
    class entry,cli blue
    class catalog,analytics green
    class storage,diary,export peach
    class sample,journal rose
    style entrada fill:#dce7fa,stroke:#5975a2,color:#17243b,rx:12px,ry:12px
    style core fill:#dceee5,stroke:#537b66,color:#17243b,rx:12px,ry:12px
    style files fill:#f5e6d9,stroke:#95664c,color:#17243b,rx:12px,ry:12px
    style demo fill:#f4dfeb,stroke:#975d80,color:#17243b,rx:12px,ry:12px
    style MAPA fill:#e4e8fb,stroke:#9b8cba,color:#232642,rx:14,ry:14
```

A [CLI](lib/reading_diary/cli.rb), iniciada por [bin/diario.rb](bin/diario.rb),
carrega o JSON pela [persistência](lib/reading_diary/storage.rb). Para
alterações, abre uma transação e aplica as regras do [catálogo](lib/reading_diary/catalog.rb)
antes de salvar. As consultas calculam o [progresso e os relatórios](lib/reading_diary/analytics.rb)
sem gravar o diário; [exportações e backups](lib/reading_diary/export.rb)
criam um arquivo separado, sem sobrescrever o destino.

A [demonstração](bin/demo.rb) percorre um caminho independente: usa a
[biblioteca ReadingJournal](lib/reading_journal.rb) em memória, sem abrir o
arquivo do diário.

## Código e roteiro de estudo

Como calcular uma sequência de dias sem confundir várias sessões no mesmo dia com vários dias? O [guia de engenharia reversa](docs/ENGENHARIA_REVERSA.md) reúne o mapa dos módulos e uma pergunta técnica baseada no projeto.

Mantido por [João Junior](https://github.com/juniordev830).


### Resumo semanal

```sh
ruby bin/diario.rb weekly leitura.json
ruby bin/diario.rb weekly leitura.json 2026-11-01 2026-11-30
ruby bin/diario.rb weekly leitura.json --book livro-1 --from 2026-11-01
```

O JSON mostra o total de páginas lidas por semana. Cada chave é a data
da segunda-feira, mesmo quando a semana cruza o início do ano. Com as
duas datas, o recorte é inclusivo: a primeira e a última semana
podem mostrar apenas parte da atividade. Use `--book ID` para restringir a um
livro e `--from` e/ou `--to` para limites inclusivos independentes, sem
combinar essas opções com datas posicionais. A consulta não altera o diário.
Veja a [especificação](docs/specs/001-resumo-semanal.md).


## Pacote fonte local e medição

Com Ruby 3.2+ e Python 3:

```sh
python tools/package_source.py
python tools/verify_source.py
ruby tools/benchmark.rb
```

O ZIP reproduzível contém apenas código, documentação, testes e CI;
não inclui diários pessoais, runtime ou dependências instaladas.
A verificação compara os bytes de duas gerações e executa ambas as suítes,
a demonstração e o fluxo CLI de cadastro/leitura/backup/exportação na
extração independente. Para reverter, use o commit anterior em outra
pasta, preservando os arquivos originais; nenhuma migração é necessária.

Em Ruby 3.3.9, Linux, exportação CSV de livros sintéticos com uma sessão
cada, mediana de três medições após aquecimento: 10 livros 0,320 ms;
1.000 livros 35,011 ms; 5.000 livros 172,915 ms. Inclui validação do estado
e geração do CSV em memória, não inclui disco ou inicialização do Ruby.
Não é teste de carga nem garantia de desempenho.

Veja [o histórico](CHANGELOG.md). Não há licença autoral declarada:
o pacote destina-se à validação privada pelo mantenedor, sem autorização
documentada de redistribuição comercial.
