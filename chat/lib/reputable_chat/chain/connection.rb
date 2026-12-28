# frozen_string_literal: true

require_relative "../chain_client"

module ReputableChat
  module Chain
    # Joining the chat to its agnostic server at boot.
    module Connection
      class Mismatch < StandardError; end

      WAIT_SECONDS = 2
      SAY_EVERY = 30

      module_function

      # Waits until the agnostic server is live -- listening, caught up with
      # the chain and not stopped for a split -- since until then it cannot
      # check a record or say what anything's state is. Called before the
      # chat opens its port, so nobody reaches a chat that cannot work yet.
      # Says what it is waiting for now and then, and waits for as long as it
      # takes; anything but "not yet" (a 404, another genesis) is raised.
      def wait_until_live(chain, say: ->(line) { warn line }, pause: ->(s) { sleep s })
        waited = 0
        loop do
          return chain.genesis
        rescue ChainClient::NotReady => e
          say.call("waiting for the agnostic server: #{e.message}") if (waited % SAY_EVERY).zero?
          pause.call(WAIT_SECONDS)
          waited += WAIT_SECONDS
        end
      end

      # Refuses to run against an agnostic server on another genesis: the
      # chat's clients sign against the committed one, so every record they
      # made would be refused there, and for no reason they could see.
      def connect!(chain, genesis:)
        theirs = chain.genesis["hash"]
        unless theirs == genesis.hash
          raise Mismatch, "the agnostic server at #{chain.url} runs genesis #{theirs}, but this chat's is " \
                          "#{genesis.hash}. Both must read the same shared/genesis/<environment>.json."
        end

        refuse_older_chain!(chain, genesis)
      end

      # An agnostic server started on a new genesis keeps whatever its
      # database already held, and answers with both chains at once. The
      # genesis is the first record a server stores, so another in its place
      # means the data is from before this one was made.
      def refuse_older_chain!(chain, genesis)
        oldest = chain.records_since(0, limit: 1).first.first
        return if oldest.nil? || oldest["hash"] == genesis.hash

        raise Mismatch, "the agnostic server at #{chain.url} runs genesis #{genesis.hash}, but its database was " \
                        "built on another, #{oldest['hash']}. Nothing on that chain carries over: stop the " \
                        "server, delete its server.db and the host.json in its host directory (keep the " \
                        "host seeds), and start it again."
      end
    end
  end
end
