#!/usr/bin/env bash
# Verifica cada variante v*.rb rodando o Brakeman no app Rails desta pasta.
#
# Para cada arquivo: pluga a query em app/queries/query_sql.rb + um controller
# que a chama com params (pra o Brakeman rastrear o taint), roda
# `bundle exec brakeman` e reporta os warnings daquela query. Depois limpa tudo.
#
# Uso:
#   ./check.sh            # todas as variantes
#   ./check.sh v2_*.rb    # so as que casarem
set -uo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT"
QDIR="$APP/app/queries"
QFILE="$QDIR/query_sql.rb"
CFILE="$APP/app/controllers/checks_controller.rb"
REL="app/queries/query_sql.rb"

if [[ ! -f "$APP/config/application.rb" ]]; then
  echo "App Rails nao encontrado em $APP (sem config/application.rb)" >&2
  exit 1
fi

FILES=("$@")
if [[ ${#FILES[@]} -eq 0 ]]; then
  FILES=("$ROOT"/v*.rb)
fi

cleanup() { rm -f "$QFILE" "$CFILE"; rmdir "$QDIR" 2>/dev/null || true; }
trap cleanup EXIT

mkdir -p "$QDIR"

for f in "${FILES[@]}"; do
  [[ -f "$f" ]] || { echo "MISSING  $f"; continue; }

  # nome da classe = primeira "class Xxx" do arquivo
  klass=$(ruby -ne 'if /^\s*class\s+(\w+)/ then puts $1; exit end' "$f")
  if [[ -z "$klass" ]]; then
    echo "$(basename "$f"): sem 'class' detectavel, pulando"
    continue
  fi

  cp "$f" "$QFILE"

  # controller que torna a query alcancavel a partir de params (taint source)
  cat > "$CFILE" <<RUBY
class ChecksController < ApplicationController
  def show
    ${klass}.new.call(params[:map_id], params[:start_at], params[:end_at])
  end
end
RUBY

  n=$(cd "$APP" && bundle exec brakeman -q --no-pager -f json 2>/dev/null \
      | ruby -rjson -e '
          d = JSON.parse(STDIN.read)
          a = d["warnings"].select { |w| w["file"] == "'"$REL"'" }
          puts a.size
          a.each { |w| STDERR.puts "    L#{w["line"]} :: #{w["message"]}" }
        ')

  printf '%-32s warnings=%s\n' "$(basename "$f")" "${n:-erro}"
done
