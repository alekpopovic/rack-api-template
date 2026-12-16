# frozen_string_literal: true

module RenderResponse
  private

  def render_success(data, status: :ok, meta: {})
    render(json: { data: data, meta: meta.merge(request_id: request.request_id) }, status: status)
  end

  def render_created(data)
    render_success(data, status: :created)
  end

  def render_collection(records, pagination:)
    render_success(records, meta: pagination)
  end

  def render_error(errors, status:)
    render(json: RackApi::Errors.payload(RackApi::Locale.errors(request.env, errors), request.request_id), status: status)
  end
end
