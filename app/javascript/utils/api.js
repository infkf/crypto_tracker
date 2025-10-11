// API utility for making requests with CSRF token

function getCsrfToken() {
  const meta = document.querySelector('meta[name="csrf-token"]');
  return meta ? meta.content : '';
}

export async function apiRequest(url, options = {}) {
  const defaultHeaders = {
    'Content-Type': 'application/json',
    'X-CSRF-Token': getCsrfToken(),
  };

  const config = {
    ...options,
    headers: {
      ...defaultHeaders,
      ...options.headers,
    },
  };

  const response = await fetch(url, config);
  
  if (!response.ok && response.status !== 422) {
    throw new Error(`API request failed: ${response.status} ${response.statusText}`);
  }

  // Return response for further processing
  return response;
}

// Convenience methods
export const api = {
  get: (url) => apiRequest(url, { method: 'GET' }),
  
  post: (url, data) => apiRequest(url, {
    method: 'POST',
    body: JSON.stringify(data),
  }),
  
  patch: (url, data) => apiRequest(url, {
    method: 'PATCH',
    body: JSON.stringify(data),
  }),
  
  put: (url, data) => apiRequest(url, {
    method: 'PUT',
    body: JSON.stringify(data),
  }),
  
  delete: (url) => apiRequest(url, { method: 'DELETE' }),
};

