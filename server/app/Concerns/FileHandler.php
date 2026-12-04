<?php

namespace App\Concerns;

use Exception;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Intervention\Image\Drivers\Gd\Driver as GdDriver;
use Intervention\Image\Drivers\Imagick\Driver as ImagickDriver;
use Intervention\Image\ImageManager;
use Intervention\Image\Interfaces\ImageInterface;

trait FileHandler
{
    protected string $storage_prefix = 'public';

    /**
     * @param UploadedFile $file
     * @param string $folder
     * @return
     */
    public function storeFile(UploadedFile $file, string $folder = 'avatar'): string
    {
        $name = Str::random(40) . "." . $file->getClientOriginalExtension();
        $file->storeAs("{$this->storage_prefix}/{$folder}", $name);
        return Storage::url($folder . '/' . $name);
    }

    public function saveImage(UploadedFile $file, $subdirectory = 'logo', $height = 300): object
    {
        \Illuminate\Support\Facades\Validator::make(['image' => $file], [
            'image' => ['required', 'file', 'max:10240',
                'mimetypes:image/jpeg,image/png,image/webp,image/gif', 'extensions:jpg,jpeg,png,webp,gif'],
        ])->validate();
        $extension = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp', 'image/gif' => 'gif'][$file->getMimeType()];
        try {
            $file_path = $subdirectory.'/'.Str::random(40).'.'.$extension;
            $encoded = (string) $this->makeImage($file, $height)->encode();
            Storage::put($this->storage_prefix.'/'.$file_path, $encoded, 'public');
            return (object) ['success' => true, 'message' => 'File uploaded successfully', 'path' => $file_path];
        } catch (Exception $exception) {
            throw \Illuminate\Validation\ValidationException::withMessages(['image' => 'Upload a valid raster image.']);
        }
    }

    public function makeImage(UploadedFile $file, $height = 300): ImageInterface
    {
        $driver = config('image.driver') === 'imagick' ? ImagickDriver::class : GdDriver::class;

        return (new ImageManager($driver))->decodeSplFileInfo($file)->scale(height: $height);
    }

    public function uploadImage(UploadedFile $uploadedFile = null, $folder = "logo", $height = 300): ?string
    {
        if (is_null($uploadedFile))
            return null;
        $file = $this->saveImage($uploadedFile, $folder, $height);
        if ($file->success)
            return Storage::url($file->path);
        return null;
    }

    public function isFile(string $path = null): bool
    {
        return Storage::exists("{$this->storage_prefix}/{$path}");
    }

    public function deleteImage(string $path = null)
    {
        return $this->deleteFile($path);
    }

    public function removeStorage($path): array|string
    {
        return str_replace('/storage', '', $path);
    }

    public function deleteFile(string $path = null)
    {
        try {
            $path = $this->removeStorage($path);
            if ($this->isFile($path))
                return Storage::delete("{$this->storage_prefix}/{$path}");
        }catch (Exception $exception){
            return $exception;
        }
    }

    public function deleteMultipleFile(array $paths): bool
    {
        foreach ($paths as $path) {
            $this->deleteFile($path);
        }

        return true;
    }

    public function filePath(string $path = null): ?string
    {
        $path = $this->removeStorage($path);
        if ($this->isFile($path))
            return Storage::url("{$this->storage_prefix}/{$path}");
        return null;
    }

    public function storeAudio(UploadedFile $file, string $folder = 'audio',$suraName)
    {
        // Optionally check if the file is an audio type
        if (!$this->isAudioFile($file)) {
            throw new Exception("The uploaded file is not a valid audio file.");
        }

        $name = $suraName . "." . $file->getClientOriginalExtension();
        $file->storeAs("{$this->storage_prefix}/{$folder}", $name);

        return Storage::url($folder . '/' . $name);
    }

    public function isAudioFile(UploadedFile $file): bool
    {
        $mimeType = $file->getMimeType();
        // Check for common audio MIME types
        return in_array($mimeType, ['audio/mpeg', 'audio/wav', 'audio/ogg', 'audio/mp4']);
    }
}
