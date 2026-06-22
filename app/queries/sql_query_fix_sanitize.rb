# Fix A: troca a interpolacao crua de `period` por placeholder nomeado com
# sanitize_sql_array. O Brakeman reconhece sanitize_sql_array([sql, binds])
# como seguro e nao reporta.
class SqlQueryFixSanitize
  def call(id, period)
    conn = ActiveRecord::Base.connection
    quoted_id = conn.quote(id)

    sql = <<~SQL.squish
      WITH base AS (
        #{window_rows(quoted_id)}
      )
      SELECT * FROM base
    SQL

    bound = ActiveRecord::Base.sanitize_sql_array([sql, { period: period }])
    conn.execute(bound)
  end

  private

  # `period` agora e um placeholder :period, resolvido pelo sanitize acima.
  def window_rows(quoted_id)
    <<~SQL.squish
      SELECT t.id, t.value FROM items t
      WHERE t.id = #{quoted_id}
        AND t.created_at >= now() - (:period)::interval
    SQL
  end
end
