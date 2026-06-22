class SqlQueryFixed
  attr_accessor :start_at, :end_at, :freq_key

  def initialize(start_at:, end_at:, freq_key:)
    @start_at = start_at
    @end_at   = end_at
    @freq_key = freq_key
  end

  def call(entry_id)
    interval = INTERVALS.dig(freq_key, :sql_period)
    freq_id  = Support[:"#{freq_key}_id"]

    template = <<~SQL.squish
      WITH base_entries AS (
        #{flow_rows}
      ), history_data AS (
        #{history("base_entries", uses_homologous: INTERVALS.dig(freq_key, :uses))}
      ), pct AS (
        #{pct("history_data")}
      ), consts AS (
        #{consts}
      )
      #{insert_query("pct", "consts")}
    SQL

    sql = ActiveRecord::Base.sanitize_sql_array([
      template,
      {
        entry_id: entry_id,
        start_at: start_at.utc.to_fs(:db),
        end_at:   end_at.utc.to_fs(:db),
        interval: interval,
        freq_id:  freq_id,
        model_id: Support[:model_id]
      }
    ])

    ActiveRecord::Base.connection.execute(sql)
  end

  private

  INTERVALS = { a: { sql_period: "3 months", uses: false } }.freeze

  # Sem #{conn.quote(...)}: os valores entram como :placeholders.
  def flow_rows
    <<~SQL.squish
      SELECT id, value, EXTRACT(DOW FROM (created_at AT TIME ZONE 'UTC')) IN (0,6) AS wknd
      FROM items
      WHERE id = :entry_id AND created_at BETWEEN :start_at AND :end_at
        AND freq_id = :freq_id
    SQL
  end

  def history(base, uses_homologous: false)
    <<~SQL.squish
      SELECT t.id FROM #{base} t
      JOIN items h ON h.id = t.id
        AND h.created_at BETWEEN (t.created_at - (:interval)::interval) AND (t.created_at - INTERVAL '1 day')
      #{"UNION ALL #{homolog(base)}" if uses_homologous}
    SQL
  end

  def homolog(base)
    "SELECT t.id FROM #{base} t JOIN items h ON h.created_at BETWEEN (now() - (:interval)::interval) AND now()"
  end

  def pct(cte) = "SELECT id, percentile_cont(0.99) WITHIN GROUP (ORDER BY value) FROM #{cte} GROUP BY id"
  def consts   = "SELECT :model_id as model_id"

  def insert_query(pct_cte, const_cte)
    <<~SQL.squish
      INSERT INTO forecasts (id, freq, model_id)
      SELECT p.id, :freq_id, c.model_id FROM #{pct_cte} p, #{const_cte} c
    SQL
  end
end

class Support; def self.[](_k) = 1; end
