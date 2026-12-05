# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tools::Pagination do
  let(:filters) { { query: "acme", limit: 10, plan_code: nil } }

  def cursor_of(payload)
    Base64.urlsafe_encode64(JSON.generate(payload), padding: false)
  end

  it "starts at page 1 without a cursor" do
    expect(described_class.page_for(nil, filters)).to eq(1)
  end

  it "makes a cursor for the next page only when the page was full" do
    cursor = described_class.next_cursor(page: 1, filters:, full: true)

    expect(described_class.page_for(cursor, filters)).to eq(2)
    expect(described_class.next_cursor(page: 1, filters:, full: false)).to be_nil
  end

  it "refuses a cursor made for other filters" do
    cursor = described_class.next_cursor(page: 1, filters:, full: true)

    expect { described_class.page_for(cursor, filters.merge(limit: 5)) }
      .to raise_error(Tools::Refused, /other filters/)
  end

  it "refuses a cursor that is not one of ours" do
    ["not base64 json", cursor_of([1]), cursor_of(page: 1, filters: {}), cursor_of(page: 2, filters: [])].each do |bad|
      expect { described_class.page_for(bad, filters) }.to raise_error(Tools::Refused, /not valid/)
    end
  end

  it "adds a line saying how to get more results" do
    expect(described_class.with_more_line("2 results", "abc"))
      .to eq("2 results\nMore results: pass cursor \"abc\" with the same filters to see the next page.")
    expect(described_class.with_more_line("2 results", nil)).to eq("2 results")
  end
end
