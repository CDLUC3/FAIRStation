class Api::V1::LeadsController < Api::V1::BaseController
  before_action :set_queue, only: %i[index decision]

  def index
    status = params.fetch(:status, "pending")
    page = positive_number(:page, 1)
    size = positive_number(:per_page, Matching::LeadQueue::LIMIT)
    return invalid_page unless Matching::LeadQueue::STATUSES.include?(status) && page && size && size <= Matching::LeadQueue::LIMIT

    page, size = 1, Matching::LeadQueue::LIMIT if status == "pending"
    leads = @queue.page(status, page, size).preload(:match_evidence, :output)
    render json: { data: serialize(leads), meta: metadata(status, page, size) }
  end

  def show
    lead = @station.candidate_matches.outside_publication_list.titled.find(params[:match_id])
    render json: serialize([ lead ]).sole
  end

  def decision
    return head :unsupported_media_type unless request.media_type == "application/json"

    result = Matching::ReviewCandidate.new.call(station: @station, candidate_id: params[:match_id],
      attributes: request.request_parameters)
    return render_failure(result.failure) if result.failure?

    render json: { data: serialize([ result.value! ]).sole, meta: { counts: @queue.counts } }
  end

  private

  def audit_fields
    return {} unless action_name == "decision" && response.successful?

    body = request.request_parameters
    { decision: body["status"], rams_user_id: body.dig("decided_by", "rams_user_id") }
  end

  def set_queue
    kinds = params.fetch(:exclude_kinds, [])
    unless kinds.is_a?(Array) && kinds.all?(String)
      return render json: { error: "Invalid exclude_kinds" }, status: :unprocessable_content
    end

    @queue = Matching::LeadQueue.new(@station, kinds)
  end

  def positive_number(key, default)
    value = params.fetch(key, default).to_s
    value.to_i if /\A[1-9]\d{0,8}\z/.match?(value)
  end

  def invalid_page
    render json: { error: "Invalid status or pagination" }, status: :bad_request
  end

  def metadata(status, page, size)
    total = @queue.counts.fetch(status.to_sym)
    { reserve: { rams_reserve_id: params[:rams_reserve_id].to_i, name: @station.name },
      status:, counts: @queue.counts, exclude_kinds: @queue.exclude_kinds, page:, per_page: size,
      total_pages: [ 1, total.fdiv(size).ceil ].max, generated_at: Time.current }
  end

  def serialize(leads)
    LeadSerializer.collection(leads, station: @station, source:)
  end

  def render_failure(error)
    if error.is_a?(CandidateMatch)
      render json: { error: "already_decided", lead: serialize([ error ]).sole }, status: :conflict
    else
      render json: { error: }, status: :unprocessable_content
    end
  end
end
