# Tokens are loaded only through current_user.api_tokens, so this policy decides
# who may use the page, never whose token is reached.
class ApiTokenPolicy < ApplicationPolicy
  def post_initialize(_)
  end

  def index?
    user&.admin?
  end

  def create?
    index?
  end

  # Not limited to admins, so a user who has lost admin can still cut off their own token.
  def revoke?
    user.present?
  end
end
