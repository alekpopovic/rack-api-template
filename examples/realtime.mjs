import {Centrifuge} from 'centrifuge'

export function connect(getToken, onNotification, origin='http://127.0.0.1:8100') {
  const client = new Centrifuge([
    {transport:'websocket', endpoint:origin.replace(/^http/,'ws')+'/connection/websocket'},
    {transport:'sse', endpoint:origin+'/connection/sse'}
  ], {getToken})
  client.on('publication', onNotification)
  client.connect()
  return client
}
