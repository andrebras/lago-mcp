# frozen_string_literal: true

module LagoApi
  # Records read from a paginated Lago list. capped is true when Lago had more pages than were read.
  PagedList = Data.define(:records, :total_count, :capped)
end
