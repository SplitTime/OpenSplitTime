class DuplicatePersonPairPolicy < ApplicationPolicy
  def post_initialize(_record)
  end

  def index?
    user.admin?
  end

  def dismiss?
    user.admin?
  end

  def scan?
    user.admin?
  end
end
