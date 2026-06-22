# Fix B: valida `period` contra uma allowlist fechada antes de interpolar.
# So valores constantes conhecidos chegam ao SQL, entao nao ha taint de entrada.
# O Brakeman para de reportar porque o valor interpolado vem de um literal do
# proprio codigo, nao do argumento.
class SqlQueryFixAllowlist
  PERIODS = {
    "30d" => "30 days",
    "3m"  => "3 months",
    "6m"  => "6 months"
  }.freeze

  def call(id, period_key)
    conn = ActiveRecord::Base.connection
    quoted_id = conn.quote(id)
    period = PERIODS.fetch(period_key)

    sql = <<~SQL.squish
      WITH base AS (
        #{window_rows(quoted_id, period)}
      )
      SELECT * FROM base
    SQL

    conn.execute(sql)
  end

  private

  # `period` so pode ser um dos literais de PERIODS — nunca a entrada crua.
  def window_rows(quoted_id, period)
    <<~SQL.squish
      SELECT t.id, t.value FROM items t
      WHERE t.id = #{quoted_id}
        AND t.created_at >= now() - INTERVAL '#{period}'
    SQL
  end
end
