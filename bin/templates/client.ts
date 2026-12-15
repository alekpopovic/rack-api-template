export const operations = OPERATIONS_JSON as const

type Options = { id?: string, body?: unknown, headers?: Record<string,string>, query?: Record<string,string> }

export function call(base: string, key: string, operation: keyof typeof operations, options: Options = {}) {
  const [method,path] = operations[operation]
  const id = options.id ?? ""
  if (path.includes("{id}") && !/^[A-Za-z0-9_-]+$/.test(id)) throw new Error("Invalid ID")
  const url = new URL(path.replace("{id}", id), base)
  url.search = new URLSearchParams(options.query).toString()
  return fetch(url, {method, redirect:"error", signal:AbortSignal.timeout(20000),
    headers:{"Api-Key":key,"Content-Type":"application/json",...options.headers}, body:JSON.stringify(options.body)})
}
