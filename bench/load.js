import http from 'k6/http'
import { check, sleep } from 'k6'

const profiles = {
  smoke: {vus: 5, duration: '15s'},
  soak: {vus: 10, duration: __ENV.SOAK_DURATION || '2h'},
  spike: {stages: [{duration:'5s',target:5},{duration:'3s',target:75},{duration:'12s',target:5}]},
  stress: {stages: [10,25,50,100,0].map(target=>({duration:'30s',target}))}
}
const config=profiles[__ENV.PROFILE || 'smoke']
if(!config) throw new Error('Invalid profile')
export const options = {
  ...config,
  thresholds: { http_req_duration: ['p(95)<250'], checks: ['rate>0.99'] }
}

export default function () {
  const response = http.get('http://api:' + (__ENV.PORT || 3000) + '/api/v1/examples', {
    headers: { 'Api-Key': __ENV.CLIENT_API_KEY }
  })
  check(response, { 'valid response': r => r.status === 200 && r.json('meta.total') === 1 })
  sleep(0.1)
}
