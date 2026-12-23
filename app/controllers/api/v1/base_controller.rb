class Api::V1::BaseController < ActionController::API
  RATE_LIMIT = 300

  before_action :identify_client
  rate_limit to: RATE_LIMIT, within: 1.minute, scope: "api", by: :rate_limit_identity, with: :too_many_requests
  before_action :authorize_reserve
  after_action :log_access

  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Lead or reserve not found" }, status: :not_found
  end

  private

  def identify_client
    response.headers["Cache-Control"] = "no-store"
    token = request.authorization.to_s[/\ABearer (\S+)\z/i, 1]
    @api_client = ApiClient.authenticate(token)
  end

  def rate_limit_identity
    @api_client ? "client:#{@api_client.id}" : "ip:#{request.remote_ip}"
  end

  def too_many_requests
    response.headers["Retry-After"] = "60"
    render json: { error: "rate_limit_exceeded" }, status: :too_many_requests
  end

  def authorize_reserve
    return unauthorized unless @api_client

    @reserve_id = (request.post? ? request.request_parameters["rams_reserve_id"] : params[:rams_reserve_id]).to_s
    return render json: { error: "Invalid reserve" }, status: :unprocessable_content unless /\A[1-9]\d{0,18}\z/.match?(@reserve_id)

    @station = @api_client.station_for!(source, @reserve_id)
  end

  def unauthorized
    response.headers["WWW-Authenticate"] = 'Bearer realm="fair-station-api"'
    render json: { error: "unauthorized" }, status: :unauthorized
  end

  def source
    Imports::SourceConnection.load(:ucnature).source
  end

  def log_access
    logger.info({ api_client_id: @api_client.id, rams_reserve_id: @reserve_id, action: action_name,
      match_id: request.path_parameters[:match_id], http_status: response.status }.merge(audit_fields).to_json)
  end

  def audit_fields
    {}
  end
end
