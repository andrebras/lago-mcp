# frozen_string_literal: true

module LagoApi
  # Bounded reading of Lago's paginated lists, for LagoApi::Client. Needs the client's private `get`.
  module Pagination
    private

    # Reads at most max_pages pages and says, through PagedList#capped, whether Lago had more.
    def get_pages(path, key, params, max_pages)
      records = []
      meta = {}
      (1..max_pages).each do |page|
        body = get(path, params.merge(page:, per_page: Client::MAX_PER_PAGE))
        records.concat(body.fetch(key))
        meta = body.fetch("meta", {})
        break if meta["next_page"].blank?
      end
      PagedList.new(records:, total_count: meta["total_count"] || records.size, capped: meta["next_page"].present?)
    end
  end
end
