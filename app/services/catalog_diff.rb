# frozen_string_literal: true

# Compares two lists of Lago catalog objects (plans, billable metrics, add-ons, coupons or taxes), matched by code.
#
# Returns the codes found on only one side, and for codes on both sides every field whose value differs, as a
# dotted path ("charges.api/standard.properties.amount"). Ids, timestamps and per-environment counters are
# ignored, lists are compared regardless of order, and nested taxes are reduced to their codes.
module CatalogDiff
  IGNORED_KEYS = %w[
    parent_id created_at updated_at active_subscriptions_count draft_invoices_count customers_count plans_count
  ].freeze
  # Lago ids differ per environment: lago_id, lago_billable_metric_id, lago_charge_filter_id, ...
  LAGO_ID = /\Alago_(\w+_)?id\z/

  module_function

  def call(here, there)
    here = index(here)
    there = index(there)
    shared = (here.keys & there.keys).sort

    {
      only_here: (here.keys - there.keys).sort,
      only_there: (there.keys - here.keys).sort,
      changed: shared.filter_map do |code|
        changes = differences(here[code], there[code])
        { code:, changes: } if changes.any?
      end
    }
  end

  def index(records)
    records.to_h { |record| [record["code"], normalize(record)] }
  end

  def normalize(value)
    case value
    when Hash then value.reject { |key, _| ignored?(key) }.to_h { |key, field| [key, normalize_field(key, field)] }
    when Array then value.map { |item| normalize(item) }.sort_by(&:to_json)
    else value
    end
  end

  def ignored?(key)
    IGNORED_KEYS.include?(key) || LAGO_ID.match?(key)
  end

  def normalize_field(key, value)
    case key
    when "charges" then charges_by_key(Array(value))
    when "taxes" then Array(value).pluck("code").sort
    else normalize(value)
    end
  end

  # Charges have no required code of their own, so they are keyed by "metric/model". A plan may charge the same
  # metric twice with the same model; later ones get "#2", "#3" so none is dropped.
  def charges_by_key(charges)
    seen = Hash.new(0)
    charges.map { |charge| normalize(charge) }.sort_by(&:to_json).to_h do |charge|
      key = charge["code"].presence || "#{charge["billable_metric_code"]}/#{charge["charge_model"]}"
      seen[key] += 1
      [seen[key] > 1 ? "#{key}##{seen[key]}" : key, charge]
    end
  end

  # Hashes are compared key by key and lists of the same length item by item, so the path points at the value
  # that changed instead of a long list that only differs near its end.
  def differences(here, there, path = nil)
    return [] if here == there

    keys = comparable_keys(here, there)
    return [{ field: path, here:, there: }] unless keys

    keys.flat_map { |key| differences(here[key], there[key], child_path(path, key)) }
  end

  def comparable_keys(here, there)
    if here.is_a?(Hash) && there.is_a?(Hash)
      (here.keys | there.keys).sort
    elsif here.is_a?(Array) && there.is_a?(Array) && here.size == there.size
      here.each_index.to_a
    end
  end

  def child_path(path, key)
    key.is_a?(Integer) ? "#{path}[#{key}]" : [path, key].compact.join(".")
  end
end
