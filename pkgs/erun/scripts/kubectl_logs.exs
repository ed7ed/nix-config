# Print kubernetes pod group logs of the given 'app' argument.
#
# Usage:
# erun kubectl_logs -n default --app my-service

defmodule KubectlLogs do
  def main() do
    {opts, []} =
      OptionParser.parse!(System.argv(),
        strict: [namespace: :string, n: :string, app: :string],
        aliases: [n: :namespace, a: :app]
      )

    namespace = opts[:namespace] || opts[:n] || "default"
    app = opts[:app] || "my-service"

    {output, 0} =
      System.cmd("kubectl", [
        "-n",
        namespace,
        "get",
        "pods",
        "-l",
        "app=#{app}",
        "-o",
        "jsonpath={.items[*].metadata.name}"
      ])

    output
    |> String.split()
    |> Enum.map(&Task.async(fn -> System.cmd("kubectl", ["-n", namespace, "logs", &1]) end))
    |> Task.await_many(20_000)
    |> Enum.each(fn {logs, 0} -> IO.write(logs) end)
  end
end

KubectlLogs.main()
