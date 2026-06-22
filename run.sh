#!/usr/bin/env bash
# Roda o Brakeman dentro do container CI e lista os warnings de query_sql.rb.
# Uso:
#   ./run.sh         # modo CI (-z, respeita brakeman.ignore)
#   ./run.sh --all   # sem -z, mostra todos os warnings do arquivo
set -euo pipefail

FILE="app/queries/query_sql.rb"
ZFLAG="-z"
[[ "${1:-}" == "--all" ]] && ZFLAG=""

CID=$(docker ps --filter name=docker-console-test-run --format '{{.Names}}' | head -1)
if [[ -z "$CID" ]]; then
  echo "Container CI (docker-console-test-run) nao encontrado. Suba o ambiente primeiro." >&2
  exit 1
fi

echo "container: $CID"
docker exec "$CID" bash -lc 'ruby -v; bundle exec brakeman --version'

docker exec "$CID" bash -lc "cd /app && bundle exec brakeman $ZFLAG -q --no-pager -f json" \
  | ruby -rjson -e '
    d = JSON.parse(STDIN.read)
    f = "'"$FILE"'"
    a = d["warnings"].select { |w| w["file"] == f }
    puts "ATIVOS em #{f}: #{a.size}"
    a.each { |w| puts "  L#{w["line"]} fp=#{w["fingerprint"][0..11]} :: #{w["message"]}" }
    puts "TOTAL ativos no repo: #{d["warnings"].size}"
  '
