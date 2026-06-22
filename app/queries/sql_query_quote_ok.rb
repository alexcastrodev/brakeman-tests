class SqlQueryQuoteOk
  attr_accessor :start_at, :end_at, :freq_key

  def initialize(start_at:, end_at:, freq_key:)
    @start_at = start_at
    @end_at   = end_at
    @freq_key = freq_key
  end

  def call(entry_id)
    conn = ActiveRecord::Base.connection

    # Aqui é por que ta inline 
    quoted_id      = conn.quote(entry_id)
    quoted_start   = conn.quote(start_at.utc.to_fs(:db))
    quoted_end     = conn.quote(end_at.utc.to_fs(:db))
    quoted_freq_id = conn.quote(Support[:"#{freq_key}_id"])
    quoted_model   = conn.quote(Support[:model_id])
    quoted_interval = conn.quote(INTERVALS.dig(freq_key, :sql_period))

    sql = <<~SQL.squish
      WITH base_entries AS (
        SELECT id, value, EXTRACT(DOW FROM (created_at AT TIME ZONE 'UTC')) IN (0,6) AS wknd
        FROM items
        WHERE id = #{quoted_id} AND created_at BETWEEN #{quoted_start} AND #{quoted_end}
          AND freq_id = #{quoted_freq_id}
      ), history_data AS (
        SELECT t.id FROM base_entries t
        JOIN items h ON h.id = t.id
          AND h.created_at BETWEEN (t.created_at - (#{quoted_interval})::interval)
                               AND (t.created_at - INTERVAL '1 day')
      ), pct AS (
        SELECT id, percentile_cont(0.99) WITHIN GROUP (ORDER BY value) AS p99
        FROM history_data GROUP BY id
      ), consts AS (
        SELECT #{quoted_model} AS model_id
      )
      INSERT INTO forecasts (id, freq, model_id)
      SELECT p.id, #{quoted_freq_id}, c.model_id FROM pct p, consts c
    SQL

    conn.execute(sql)
  end

  private

  INTERVALS = { a: { sql_period: "3 months" } }.freeze
end

class Support; def self.[](_k) = 1; end
