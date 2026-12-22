# frozen_string_literal: true

module Quolle
  module Resources
    # Request-body helpers shared by the resources.
    module Body
      # Marks an argument that wasn't passed, where +nil+ means "clear it".
      UNSET = Object.new.tap { |o| def o.inspect = "UNSET" }.freeze

      module_function

      # Leaves out +nil+ and unpassed values.
      def compact(fields)
        fields.reject { |_, v| v.nil? || v.equal?(UNSET) }
      end

      # For arguments that default to UNSET: anything passed is sent, +nil+
      # included (as null, which the API reads as "clear this").
      def nullable(fields)
        fields.reject { |_, v| v.equal?(UNSET) }
      end
    end
  end
end
