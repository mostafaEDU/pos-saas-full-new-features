import { v2 as cloudinary } from 'cloudinary'
import { env } from '../config.js'

if (env.cloudinaryEnabled) {
  cloudinary.config({
    cloud_name: env.CLOUDINARY_CLOUD_NAME,
    api_key:    env.CLOUDINARY_API_KEY,
    api_secret: env.CLOUDINARY_API_SECRET,
  })
}

/** Upload a product image buffer to Cloudinary. Returns null when Cloudinary is not configured. */
export async function uploadProductImage(
  buffer: Buffer,
  businessId: string,
  productId: string,
): Promise<string | null> {
  if (!env.cloudinaryEnabled) return null

  const result = await new Promise<{ secure_url: string }>((resolve, reject) => {
    const stream = cloudinary.uploader.upload_stream(
      {
        folder:     `pos-saas/${businessId}/products`,
        public_id:  productId,
        overwrite:  true,
        resource_type: 'image',
      },
      (error, uploadResult) => {
        if (error || !uploadResult) reject(error ?? new Error('Upload failed'))
        else resolve(uploadResult as { secure_url: string })
      },
    )
    stream.end(buffer)
  })

  return result.secure_url
}
