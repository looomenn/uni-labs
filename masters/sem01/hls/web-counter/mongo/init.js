const config = {
	_id: 'hls-rs',
	members: [
		{ _id: 0, host: 'host.docker.internal:27117' },
		{ _id: 1, host: 'host.docker.internal:27118' },
		{ _id: 2, host: 'host.docker.internal:27119' },
	],
}

printjson(rs.initiate(config))
