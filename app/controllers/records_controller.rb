class RecordsController < ApplicationController
  def index
    sql = "SELECT * FROM records WHERE map_id = '#{params[:map_id]}'"
    render json: ActiveRecord::Base.connection.execute(sql).to_a
  end
end
