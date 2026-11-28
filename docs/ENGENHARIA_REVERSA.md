# Engenharia reversa e estudo — Diário de Leitura

## Objetivo e fluxo

Registro local de leitura, sessões, metas e estatísticas. reading_diary.rb reúne as operações principais. catalog.rb administra livros e metas, e analytics.rb consolida sessões e progresso.

**Tecnologias identificadas** · Ruby.

**Revisão de referência** · `161de8541969`.

## Mapa do código

| Caminho | Papel de leitura | Símbolos selecionados |
| --- | --- | --- |
| [bin/demo.rb](../bin/demo.rb) | Implementação | — |
| [bin/diario.rb](../bin/diario.rb) | Implementação | — |
| [lib/reading_diary.rb](../lib/reading_diary.rb) | Implementação | `ReadingDiary`, `Error`, `self.empty`, `self.books`, `self.add_book`, `self.add_session`, `self.summary` |
| [lib/reading_diary/analytics.rb](../lib/reading_diary/analytics.rb) | Implementação | `ReadingDiary`, `self.daily_pages_for`, `self.daily_pages`, `self.validate_range`, `self.book_report`, `self.overview`, `self.reading_streak`, `self.period_report`, `self.goal_report` |
| [lib/reading_diary/catalog.rb](../lib/reading_diary/catalog.rb) | Implementação | `ReadingDiary`, `self.validate`, `self.find_book`, `self.rename_book`, `self.set_tags`, `self.set_goal`, `self.undo_last_session`, `self.remove_book`, `self.search_books` |
| [lib/reading_diary/cli.rb](../lib/reading_diary/cli.rb) | Ponto de leitura para entrada ou composição | `ReadingDiary`, `CLI`, `run`, `dispatch`, `mutate`, `number`, `expect`, `expect_between` |
| [lib/reading_diary/export.rb](../lib/reading_diary/export.rb) | Implementação | `ReadingDiary`, `Export`, `safe_cell`, `csv`, `books_csv`, `sessions_csv`, `daily_csv`, `export`, `write_new_file` |
| [lib/reading_diary/storage.rb](../lib/reading_diary/storage.rb) | Implementação | `ReadingDiary`, `Storage`, `load`, `save`, `transaction`, `backup`, `check_path`, `sync_directory` |
| [lib/reading_journal.rb](../lib/reading_journal.rb) | Implementação | `ReadingJournal`, `initialize`, `add_book`, `record`, `progress`, `ids`, `to_json`, `self.from_json` |

## Roteiro de estudo e desenvolvimento

1. Comece pelo fluxo descrito acima e localize seus pontos de entrada no mapa. Acompanhe uma entrada válida até a transformação ou a resposta.
2. Abra um teste relacionado ao fluxo e descreva qual regra ele protege. Compare o tratamento esperado para entradas válidas, inválidas e nos limites.
3. Ao adicionar uma regra, determine qual módulo controla o dado e cubra o caso nesse nível. Em seguida, confira o efeito no comando, na API ou na interface de entrada.

**Pergunta de entrevista**

Como calcular uma sequência de dias sem confundir várias sessões no mesmo dia com vários dias?

## Testes versionados

Arquivos para começar a leitura dos cenários de teste: [test/reading_journal_test.rb](../test/reading_journal_test.rb), [test/test_analytics.rb](../test/test_analytics.rb), [test/test_catalog.rb](../test/test_catalog.rb), [test/test_cli.rb](../test/test_cli.rb), [test/test_diary.rb](../test/test_diary.rb), [test/test_export.rb](../test/test_export.rb), [test/test_storage.rb](../test/test_storage.rb).

Os comandos e versões de runtime usados no CI ficam em [.github/workflows/ci.yml](../.github/workflows/ci.yml), [.github/workflows/ruby-reading-cli.yml](../.github/workflows/ruby-reading-cli.yml).

[Voltar ao README](../README.md).
