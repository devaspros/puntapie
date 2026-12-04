# Planes de suscripción del sistema (Free, Pro, Business).
# Define límites y capacidades generales por plan.
class Plan < ApplicationRecord
  FREE = "free".freeze

  scope :active, -> { where(active: true) }

  has_many :subscriptions

  validates :code, presence: true, uniqueness: true
  validates :name, presence: true
  validates :max_members, numericality: { greater_than: 0 }
end

# == Schema Information
#
# Table name: plans
#
#  id            :integer          not null, primary key
#  code          :string           not null
#  name          :string           not null
#  description   :text
#  max_members   :integer          default(1)
#  active        :boolean          default(TRUE)
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#
# Indexes
#
#  index_plans_on_code  (code) UNIQUE
#
