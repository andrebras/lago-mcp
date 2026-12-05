# frozen_string_literal: true

module Tools
  # Cursors for list-style tools, so a program can page through results. A cursor is an opaque string: base64 of
  # {page, filters}. The filters (including the page size) are kept so that a cursor used with different filters
  # is refused instead of silently returning the wrong page.
  module Pagination
    CURSOR_SCHEMA = {
      type: "string", description: "next_cursor from a previous answer, to get the next page (same filters)"
    }.freeze

    module_function

    # The page to read: 1 without a cursor, else the cursor's page once its filters match this call's.
    def page_for(cursor, filters)
      return 1 if cursor.nil?

      page, cursor_filters = decode(cursor)
      raise Refused, "This cursor was made for other filters. Pass the same filters as the call that returned it." \
        unless cursor_filters == normalize(filters)

      page
    end

    # The cursor for the page after `page`, or nil when this page was not full (no more results).
    def next_cursor(page:, filters:, full:)
      return unless full

      Base64.urlsafe_encode64(JSON.generate({ page: page + 1, filters: normalize(filters) }), padding: false)
    end

    # The text a list tool returns, with a last line telling the reader how to get the next page.
    def with_more_line(text, cursor)
      return text if cursor.nil?

      "#{text}\nMore results: pass cursor \"#{cursor}\" with the same filters to see the next page."
    end

    def decode(cursor)
      data = JSON.parse(Base64.urlsafe_decode64(cursor))
      raise ArgumentError unless data.is_a?(Hash) && data["page"].is_a?(Integer) && data["page"] > 1 &&
                                 data["filters"].is_a?(Hash)

      data.values_at("page", "filters")
    rescue ArgumentError, JSON::ParserError
      raise Refused, "This cursor is not valid. Use the next_cursor of a previous answer, unchanged."
    end

    # Filters as they come back from JSON, so a decoded cursor compares equal to the call's filters.
    def normalize(filters)
      JSON.parse(JSON.generate(filters.compact))
    end
  end
end
