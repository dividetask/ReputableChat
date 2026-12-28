# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("lib", __dir__)

require "reputable_chat/app"
require "reputable_chat/server_config"
require "reputable_chat/genesis"
require "reputable_chat/host"
require "reputable_chat/nudges"

settings = ReputableChat::ServerConfig.load

ReputableChat::App.store  = ReputableChat::Store::Database.new(settings.fetch("database_url"))
ReputableChat::App.limits = settings.fetch("limits")
ReputableChat::App.images = ReputableChat::Store::Images.new(
  settings.fetch("image_root"), max_bytes: settings.fetch("limits").fetch("image_bytes")
)
ReputableChat::App.origins = settings.fetch("origin")
# Loaded at boot, and verified as it loads: a genesis that has been edited or
# truncated would otherwise put every client on a slightly different chain and
# show up only as signatures failing for no visible reason.
ReputableChat::App.genesis = ReputableChat::Genesis.current
# The genesis avatar is committed rather than uploaded, because the record
# naming it is read before any client has fetched anything. Adopting it into
# the image store keeps one serving path for every image.
ReputableChat::App.genesis.install_icon(ReputableChat::App.images)
# The chain is the agnostic server's. The chat refuses to run against one on
# another genesis, and keeps a copy of the records it shows.
ReputableChat::App.chain = ReputableChat::ChainClient.new(settings.fetch("chain_socket"))
# Nothing happens, the port included, until the agnostic server is live:
# Puma loads this file before it binds.
ReputableChat::Chain::Connection.wait_until_live(ReputableChat::App.chain)
ReputableChat::Chain::Connection.connect!(ReputableChat::App.chain, genesis: ReputableChat::App.genesis)
ReputableChat::App.store.refuse_another_genesis(ReputableChat::App.genesis.hash)
ReputableChat::App.mirror = ReputableChat::Chain::Mirror.new(
  ReputableChat::App.store, ReputableChat::App.chain, chat_notices: ReputableChat::App::NOTICE_KINDS
)
# Every chat server has a host account, and it is the agnostic server's: the
# chat signs with that server's working seed, and refuses to run if the two
# are not one account.
ReputableChat::App.host = ReputableChat::Host.join(ReputableChat::App.chain, seed_path: settings.fetch("host_seed"))
# Announced to other chat servers on the first boot with an address, and again
# only when the address changes, so they can fetch its people's files.
ReputableChat::Chain::Service.announce!(chain: ReputableChat::App.chain, mirror: ReputableChat::App.mirror,
                                        host: ReputableChat::App.host, url: settings.fetch("url"))
# What the chat learns fetching from other chat servers moves the agnostic
# server's ratings of them, by nudges the chat computes.
nudges = ReputableChat::Nudges.new(
  store: ReputableChat::App.store, chain: ReputableChat::App.chain,
  step: settings.fetch("file_peers").fetch("nudge_step"),
  missing_penalty: settings.fetch("file_peers").fetch("missing_penalty")
)
ReputableChat::App.files = ReputableChat::FilePeers.new(
  mirror: ReputableChat::App.mirror, chain: ReputableChat::App.chain, images: ReputableChat::App.images,
  host: ReputableChat::App.host, allow_private: settings.fetch("allow_private_peers"),
  require_https: ReputableChat::Environment.production?,
  missing_penalty: settings.fetch("file_peers").fetch("missing_penalty"),
  reporter: ->(account, outcome) { nudges.record(account, outcome) }
)

run ReputableChat::App.freeze.app
