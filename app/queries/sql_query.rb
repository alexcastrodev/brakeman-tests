class SqlQuery
  def call(id, period)
    conn = ActiveRecord::Base.connection
    quoted_id = conn.quote(id)

    sql = <<~SQL.squish
      WITH base AS (
        #{window_rows(quoted_id, period)}
      )
      SELECT * FROM base
    SQL

    conn.execute(sql)
  end

  private

  def window_rows(quoted_id, period)
    <<~SQL.squish
      SELECT t.id, t.value FROM items t
      WHERE t.id = #{quoted_id}
        AND t.created_at >= now() - INTERVAL '#{period}'
    SQL
  end
end
