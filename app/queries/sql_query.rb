class SqlQuery
  attr_accessor :start_at, :end_at, :freq_key

  def initialize(start_at:, end_at:, freq_key:)
    @start_at = start_at; @end_at = end_at; @freq_key = freq_key
  end

  def call(entry_id)
    conn = ActiveRecord::Base.connection
    quoted_id    = conn.quote(entry_id)
    quoted_start = conn.quote(start_at.utc.to_fs(:db))
    quoted_end   = conn.quote(end_at.utc.to_fs(:db))
    interval     = INTERVALS.dig(freq_key, :sql_period)

    sql = <<~SQL.squish
      WITH base_entries AS (
        #{flow_rows(quoted_id, conn.quote(ForecastSupport[:x]), quoted_start, quoted_end)}
      ), history_data AS (
        #{history("base_entries", interval, uses_homologous: INTERVALS.dig(freq_key, :uses))}
      ), pct AS (
        #{pct("history_data")}
      ), consts AS (
        #{consts}
      )
      #{insert_query("pct", "consts", Support[:"#{freq_key}_id"])}
    SQL

    conn.execute(sql)
  end

  private

  INTERVALS = { a: { sql_period: "3 months", uses: false } }.freeze

  def flow_rows(qid, qfreq, qstart, qend)
    <<~SQL.squish
      SELECT id, value, EXTRACT(DOW FROM (created_at AT TIME ZONE 'UTC')) IN (0,6) AS wknd
      FROM items
      WHERE id = #{qid} AND created_at BETWEEN #{qstart} AND #{qend}
        AND freq_id = #{qfreq}
    SQL
  end

  def history(base, interval, uses_homologous: false)
    <<~SQL.squish
      SELECT t.id FROM #{base} t
      JOIN items h ON h.id = t.id
        AND h.created_at BETWEEN (t.created_at - INTERVAL '#{interval}') AND (t.created_at - INTERVAL '1 day')
      #{"UNION ALL #{homolog(base, interval)}" if uses_homologous}
    SQL
  end

  def homolog(base, interval)
    "SELECT t.id FROM #{base} t JOIN items h ON h.created_at BETWEEN (now() - INTERVAL '#{interval}') AND now()"
  end

  def pct(cte) = "SELECT id, percentile_cont(0.99) WITHIN GROUP (ORDER BY value) FROM #{cte} GROUP BY id"
  def consts   = "SELECT #{Support[:model_id]} as model_id"

  def insert_query(pct_cte, const_cte, frequency_type_id)
    <<~SQL.squish
      INSERT INTO forecasts (id, freq, model_id)
      SELECT p.id, #{frequency_type_id}, c.model_id FROM #{pct_cte} p, #{const_cte} c
    SQL
  end
end

class Support; def self.[](_k) = 1; end
class ForecastSupport; def self.[](_k) = 1; end
