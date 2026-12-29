# For policies whose records belong to an Organization, directly or through a parent.
#
# Checks the organization rather than the record, because User#authorized_fully? is true
# for any new record. The including policy must define `destination_organization`, returning
# nil if the record has no parent.
module AuthorizedByOrganization
  def new?
    authorized_to_edit_destination?
  end

  def create?
    authorized_to_edit_destination?
  end

  def update?
    authorized_to_edit_destination?
  end

  private

  def authorized_to_edit_destination?
    return true if user.admin?

    destination_organization.present? && user.authorized_to_edit?(destination_organization)
  end
end
