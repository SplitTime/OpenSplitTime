# Connections are found only through OauthApplication.connected_for(current_user),
# so this policy decides who may use the page, never whose connections are reached.
# Any signed-in user may see and disconnect their own, so someone who loses admin
# can still cut off a client.
class ConnectedAppPolicy < ApplicationPolicy
  def post_initialize(_)
  end

  def index?
    user.present?
  end

  def destroy?
    index?
  end
end
