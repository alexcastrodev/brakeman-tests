# Reprodução de SQL injection do Brakeman

App Rails mínimo que isola o padrão de SQL injection flaggado pelo Brakeman:
um fragmento SQL com interpolação crua de um período (`INTERVAL '#{period}'`)
montado numa CTE e enviado ao `conn.execute`.

## Testar

```bash
bundle exec brakeman
```
