# frozen_string_literal: true

# The MCP transport runs in stateless mode, so any number of threads, workers or replicas is safe.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

port ENV.fetch("PORT", 3000)

plugin :tmp_restart

pidfile ENV.fetch("PIDFILE") if ENV.key?("PIDFILE")
