class CourseGroupCourse < ApplicationRecord
  has_paper_trail

  belongs_to :course_group
  belongs_to :course
end
