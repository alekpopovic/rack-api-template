import http from 'k6/http'
import { check, sleep } from 'k6'

export const options = {
  vus: 5, duration: '15s',
  thresholds: { http_req_duration: ['p(95)<250'], checks: ['rate>0.99'] }
}

export default function () {
  const response = http.get('http://api:' + (__ENV.PORT || 3000) + '/api/v1/examples', {
    headers: { 'Api-Key': __ENV.CLIENT_API_KEY }
  })
  check(response, { 'valid response': r => r.status === 200 && r.json('meta.total') === 1 })
  sleep(0.1)
}
