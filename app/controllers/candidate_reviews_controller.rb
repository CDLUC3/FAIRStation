class CandidateReviewsController < ApplicationController
  before_action :require_manager
  before_action :load_station

  def index
    @page = [ params[:page].to_i, 1 ].max
    @matches = @station.candidate_matches.where(review_status: "pending").includes(:output, :research_activity)
      .order(score: :desc, id: :asc).offset((@page - 1) * 25).limit(26).to_a
    @more = @matches.size > 25
    @matches = @matches.first(25)
  end

  def update
    match = @station.candidate_matches.find(params[:id])
    status = { "confirm" => "confirmed", "dismiss" => "rejected" }[params[:decision]]
    return head :unprocessable_entity unless status
    return render plain: "This candidate changed. Reload the queue to review it.", status: :conflict unless record_decision(match, status)
    Exports::DeliverZotero.new(match.zotero_export).call if status == "confirmed"
    notice = match.zotero_export&.status == "failed" ? "Confirmed. Zotero delivery needs attention." : "Review saved."
    redirect_to station_candidate_reviews_path(@station), status: :see_other, notice:
  end

  private

  def record_decision(match, status)
    match.with_lock do
      next false unless current_review?(match)
      match.record_review!(status:, score: match.score, evidence: match.review_evidence, note: "Reviewed by #{@manager}")
      match.create_zotero_export! if status == "confirmed"
      true
    end
  end

  def current_review?(match)
    match.review_status == "pending" && CandidateMatch.signed_id_verifier.verified(params[:snapshot], purpose: :candidate_review) == match.review_version
  end

  def require_manager
    no_store
    authenticate_or_request_with_http_basic("FAIR Station review") do |login, password|
      grant = Rails.configuration.x.pilot_reviewers[login.to_sym] if login.present?
      next unless grant && password.present? && ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(password), grant[:password_sha256].to_s)
      @manager = login
      @station_ids = Array(grant[:station_ids])
      true
    end
  end

  def load_station
    @station = Station.where(id: @station_ids).find(params[:station_id])
  end
end
