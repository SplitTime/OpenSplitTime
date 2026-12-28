# The current request's parameters, for building a link or redirect back to the same page.
#
# Rails reads some keys as instructions about where a URL points rather than as query parameters.
# Those must never come from the visitor, so use this instead of passing request.params to link_to,
# url_for, redirect_to or a route helper.
module LinkParams
  URL_OPTIONS = [
    *ActionDispatch::Routing::RouteSet::RESERVED_OPTIONS,
    :_recall,
    :password,
    :path_params,
    :relative_url_root,
    :use_route,
    :user,
  ].map(&:to_s).freeze

  def self.from(request)
    request.params.with_indifferent_access.except(*URL_OPTIONS)
  end
end
