require "http/client"
require "json"
require "socket"
require "uri"

module Docr
  class Client
    Log = ::Log.for(self)

    getter host : String

    SOCKET_PATHS = [
      Path.home / ".docker" / "run" / "docker.sock",
      Path["/var/run/docker.sock"],
    ]

    def initialize(@host = self.class.detect_host)
      @uri = URI.parse(@host)

      case @uri.scheme
      when "unix"
      when "tcp", "http", "https"
        raise ArgumentError.new("Missing host in Docker URI: #{@host}") unless @uri.host
      else
        raise ArgumentError.new("Unsupported Docker host scheme: #{@uri.scheme}")
      end
    end

    # Opens a new connection for each request. A client built on a raw
    # socket can't reconnect once the daemon closes the connection, and
    # connecting to a local socket is cheap.
    private def connect : HTTP::Client
      if @uri.scheme == "unix"
        HTTP::Client.new(UNIXSocket.new(@uri.path))
      else
        tls = @uri.scheme == "https"
        port = @uri.port || (tls ? 2376 : 2375)
        HTTP::Client.new(@uri.host.to_s, port, tls: tls)
      end
    end

    protected def self.detect_host : String
      if ENV.has_key?("DOCKER_HOST")
        Log.debug { "Using DOCKER_HOST=#{ENV["DOCKER_HOST"]}" }

        return ENV["DOCKER_HOST"]
      end

      path = SOCKET_PATHS.find { |sock| File.exists?(sock) }
      raise Error.new("Docker socket not found. Set DOCKER_HOST or ensure Docker is running.") unless path

      host = URI.new(scheme: "unix", host: "", path: path.to_s).to_s
      Log.debug { "Detected Docker socket: #{host}" }
      host
    end

    def self.available? : Bool
      detect_host
      true
    rescue Error
      false
    end

    def images : Images
      @images ||= Images.new(self)
    end

    def containers : Containers
      @containers ||= Containers.new(self)
    end

    def call(
      method : String,
      url : String | URI,
      headers : HTTP::Headers? = nil,
      body : IO | Slice(UInt8) | String | Nil = nil,
      &
    )
      Log.debug { "#{method} #{url}" }

      resource = url.is_a?(URI) ? url.to_s : url

      # Never let an exception escape the exec block. HTTP::Client treats a
      # raising block like a stale connection and retries the request: an
      # IO-backed client then fails with "cannot be reconnected", and a TCP
      # client sends the request a second time.
      failure : Exception? = nil
      result = nil

      client = connect
      begin
        client.exec(method, resource, headers, body) do |response|
          if response.success?
            # Wrapped in a tuple so a block that returns nil is still a result.
            result = {yield response}
          else
            failure = Error.new(response.body_io.gets_to_end, response.status_code)
          end
        rescue ex
          failure = ex
        end
      ensure
        client.close
      end

      if ex = failure
        raise ex
      end

      if value = result
        value[0]
      else
        raise Error.new("Unexpected end of Docker API response for #{method} #{resource}")
      end
    end
  end
end
