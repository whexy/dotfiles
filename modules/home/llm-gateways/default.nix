# The model gateways agents reach: CLIProxyAPI and magpie.
#
# Each has a tailnet origin, and a public one behind a Cloudflare Access
# application, where every request also needs its service-token headers
# (`dotfiles.cloudflareAccess.serviceToken`). A home on the tailnet
# (`tailnet`) reaches the tailnet origins directly, one with a tailnet relay
# (`relay`) through its relay, and only a home on neither the public ones.
# The API keys are agenix secrets; each consumer declares `secrets` in its own
# gate, reads the files at run time, and sends them its own way.
args@{
  config,
  lib,
  pkgs,
  flake,
  ...
}:
let
  cfg = config.dotfiles.llmGateways;
  relay = config.dotfiles.tailnetRelay;
  access = config.dotfiles.cloudflareAccess.serviceToken;
  # agenix paths are shell fragments ("''${XDG_RUNTIME_DIR}/agenix/..." on
  # Linux, "$(getconf DARWIN_USER_TEMP_DIR)/agenix/..." on Darwin), so a
  # consumer expands them at run time.
  secretPath = name: config.age.secrets.${name}.path;
  gateway = lib.types.submodule {
    options = {
      name = lib.mkOption {
        type = lib.types.str;
        description = "Display name.";
      };
      baseUrl = lib.mkOption {
        type = lib.types.str;
        description = "Public origin of the gateway's OpenAI- and Anthropic-compatible endpoints.";
      };
      tailnetUrl = lib.mkOption {
        type = lib.types.str;
        description = ''
          The gateway's tailnet origin, which serves the same endpoints with
          no Cloudflare Access in front.
        '';
      };
      apiKeyPath = lib.mkOption {
        type = lib.types.str;
        description = "agenix path of the gateway's API key.";
      };
      catalogPath = lib.mkOption {
        type = lib.types.str;
        description = ''
          Path of the gateway's Codex model catalog, whose records carry the
          display names, limits, and reasoning levels the OpenAI-shaped list
          omits. Agents list the gateway's models from it.
        '';
      };
      catalogUrl = lib.mkOption {
        type = lib.types.str;
        description = "The catalog on the public origin.";
      };
      qualifiedIds = lib.mkOption {
        type = lib.types.bool;
        description = "Whether model IDs are `<provider>/<model>` rather than the upstream's own.";
      };
      websockets = lib.mkOption {
        type = lib.types.bool;
        description = "Whether the gateway serves Responses over a WebSocket.";
      };
      searchRoutes = lib.mkOption {
        type = lib.types.nullOr (lib.types.listOf lib.types.str);
        description = ''
          Routes (`owned_by` in /v1/models) whose models search with a hosted
          search tool; null when every model can.
        '';
      };
      relayPort = lib.mkOption {
        type = lib.types.port;
        description = "Loopback port of the gateway's tailnet relay forward.";
      };
    };
  };

  route = lib.types.submodule {
    options = {
      baseUrl = lib.mkOption {
        type = lib.types.str;
        description = "Origin of the gateway's endpoints on this route.";
      };
      catalogUrl = lib.mkOption {
        type = lib.types.str;
        description = "The gateway's catalog on this route.";
      };
      secrets = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        description = "Environment variable to the agenix path of its value, besides the gateway's API key.";
      };
      secretHeaders = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        description = "HTTP header to the variable in `secrets` holding its value.";
      };
      relayCheck = lib.mkOption {
        type = lib.types.attrs;
        description = ''
          `listeners`, the relay addresses on this route, and `listenerCheck`,
          the command a client runs on them before it sends credentials
          there; empty on the public route.
        '';
      };
      replacedBaseUrls = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        description = "The other routes' origins, which a saved selection may still name.";
      };
    };
  };

  relayUrl = gateway: "http://127.0.0.1:${toString gateway.relayPort}";
  otherOrigins =
    gateway: own:
    lib.filter (url: url != own) [
      gateway.baseUrl
      gateway.tailnetUrl
      (relayUrl gateway)
    ];

  # The access headers' values never reach the store: clients read the
  # variables from the agenix paths at run time.
  publicRoute = gateway: {
    inherit (gateway) baseUrl catalogUrl;
    secrets = {
      CF_ACCESS_CLIENT_ID = access.idPath;
      CF_ACCESS_CLIENT_SECRET = access.secretPath;
    };
    secretHeaders = {
      "CF-Access-Client-Id" = "CF_ACCESS_CLIENT_ID";
      "CF-Access-Client-Secret" = "CF_ACCESS_CLIENT_SECRET";
    };
    relayCheck = { };
    replacedBaseUrls = otherOrigins gateway gateway.baseUrl;
  };

  tailnetRoute = gateway: {
    baseUrl = gateway.tailnetUrl;
    catalogUrl = gateway.tailnetUrl + gateway.catalogPath;
    secrets = { };
    secretHeaders = { };
    relayCheck = { };
    replacedBaseUrls = otherOrigins gateway gateway.tailnetUrl;
  };

  relayRoute =
    id: gateway:
    let
      forward = relay.forwards.${id};
    in
    {
      baseUrl = forward.url;
      catalogUrl = forward.url + gateway.catalogPath;
      secrets = { };
      secretHeaders = { };
      relayCheck = {
        listeners = [ forward.address ];
        listenerCheck = relay.checker;
      };
      replacedBaseUrls = otherOrigins gateway forward.url;
    };
in
{
  options.dotfiles.llmGateways = {
    gateways = lib.mkOption {
      type = lib.types.attrsOf gateway;
      readOnly = true;
      description = "The gateways, keyed by the provider ID each agent registers them under.";
      defaultText = lib.literalMD "CLIProxyAPI and magpie";
      default = {
        cliproxyapi = rec {
          name = "CLIProxyAPI";
          baseUrl = "https://llm.clusters.work";
          tailnetUrl = "https://${flake.lib.tailnetHost "cpa"}";
          apiKeyPath = secretPath "ai-proxy-api-key";
          # `client_version` selects the Codex catalog over OpenAI's list.
          catalogPath = "/v1/models?client_version=${pkgs.llm-agents.codex.version}";
          catalogUrl = baseUrl + catalogPath;
          qualifiedIds = false;
          websockets = true;
          relayPort = 47301;
          # Antigravity drops the hosted search tool, and Chat Completions
          # upstreams turn a Messages search tool into a client function the
          # agent cannot run.
          searchRoutes = [
            "openai"
            "anthropic"
            "xai"
          ];
        };
        magpie = rec {
          name = "magpie";
          baseUrl = "https://magpie.clusters.work";
          tailnetUrl = "https://${flake.lib.tailnetHost "magpie"}";
          apiKeyPath = secretPath "magpie-api-key";
          # /v1/models ignores `client_version` and answers OpenAI's list.
          catalogPath = "/v1/codex/models";
          catalogUrl = baseUrl + catalogPath;
          # Every model is `<magpie provider>/<model>`, such as
          # `claude/claude-opus-5-5`; the part after the slash is the upstream's ID.
          qualifiedIds = true;
          # Responses over a WebSocket is refused with 426.
          websockets = false;
          # A provider that cannot search itself is answered by magpie's own
          # search.
          searchRoutes = null;
          relayPort = 47302;
        };
      };
    };

    secrets = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      readOnly = true;
      description = "The `age.secrets` every consumer of the gateways declares.";
      default = {
        ai-proxy-api-key.file = ../../../secrets/ai-proxy-api-key.age;
        # A magpie gateway key, made under Gateway → Gateway keys in its web UI.
        magpie-api-key.file = ../../../secrets/magpie-api-key.age;
      };
    };

    tailnet.enable = lib.mkOption {
      type = lib.types.bool;
      default = args.osConfig.dotfiles.network.tailscale.enable or false;
      defaultText = lib.literalExpression "osConfig.dotfiles.network.tailscale.enable or false";
      description = ''
        Whether this home is on the tailnet, so that every agent reaches the
        gateways' tailnet origins directly, with no Cloudflare Access. A
        standalone home on the tailnet sets it itself.
      '';
    };

    relay = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = config.dotfiles.tailnetRelay.enable;
        defaultText = lib.literalExpression "config.dotfiles.tailnetRelay.enable";
        description = ''
          Whether Claude Code and Codex reach the gateways' tailnet origins
          through this home's tailnet relay instead of their public ones.
          OpenCode stays on the public origins: its plugin does not check
          who holds the relay's port.
        '';
      };
    };

    routes = lib.mkOption {
      type = lib.types.attrsOf route;
      readOnly = true;
      default = lib.mapAttrs (
        id: gateway:
        if cfg.relay.enable then
          relayRoute id gateway
        else if cfg.tailnet.enable then
          tailnetRoute gateway
        else
          publicRoute gateway
      ) cfg.gateways;
      defaultText = lib.literalMD "each gateway's relay route where `relay.enable` is set, its tailnet route where `tailnet.enable` is, otherwise its public route";
      description = "How Claude Code, Codex and agy reach each gateway, keyed like `gateways`.";
    };
  };

  config = lib.mkIf cfg.relay.enable {
    dotfiles.tailnetRelay.forwards = lib.mapAttrs (_: gateway: {
      port = gateway.relayPort;
      upstream = gateway.tailnetUrl;
    }) cfg.gateways;
  };
}
