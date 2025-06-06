import { useState, useRef } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Upload, X, FileAudio, AlertCircle } from "lucide-react";
import { useToast } from "@/hooks/use-toast";

interface FileUploadProps {
  onFileSelect: (file: File) => void;
  disabled?: boolean;
  acceptedFormats?: string[];
}

export default function FileUpload({ 
  onFileSelect, 
  disabled = false,
  acceptedFormats = ['.wav', '.m4a', '.mp3', '.webm', '.ogg'] 
}: FileUploadProps) {
  const [dragActive, setDragActive] = useState(false);
  const [selectedFile, setSelectedFile] = useState<File | null>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const { toast } = useToast();

  const validateFile = (file: File): boolean => {
    // Check file type
    const validTypes = [
      'audio/wav', 'audio/wave', 'audio/x-wav',
      'audio/mp4', 'audio/m4a', 'audio/aac',
      'audio/mpeg', 'audio/mp3',
      'audio/webm', 'audio/ogg'
    ];
    
    if (!validTypes.includes(file.type)) {
      // Also check file extension as fallback
      const extension = file.name.toLowerCase().split('.').pop();
      const validExtensions = ['wav', 'm4a', 'mp3', 'webm', 'ogg', 'aac'];
      
      if (!extension || !validExtensions.includes(extension)) {
        toast({
          title: "Invalid File Type",
          description: "Please upload a WAV, M4A, MP3, WebM, or OGG audio file.",
          variant: "destructive"
        });
        return false;
      }
    }

    // Check file size (max 50MB)
    const maxSize = 50 * 1024 * 1024; // 50MB
    if (file.size > maxSize) {
      toast({
        title: "File Too Large",
        description: "Please upload an audio file smaller than 50MB.",
        variant: "destructive"
      });
      return false;
    }

    // Check minimum file size (1KB)
    if (file.size < 1024) {
      toast({
        title: "File Too Small",
        description: "The audio file appears to be corrupted or empty.",
        variant: "destructive"
      });
      return false;
    }

    return true;
  };

  const handleFile = (file: File) => {
    if (validateFile(file)) {
      setSelectedFile(file);
      onFileSelect(file);
      toast({
        title: "File Selected",
        description: `${file.name} (${formatFileSize(file.size)}) ready for transcription.`
      });
    }
  };

  const handleDrag = (e: React.DragEvent) => {
    e.preventDefault();
    e.stopPropagation();
    if (e.type === "dragenter" || e.type === "dragover") {
      setDragActive(true);
    } else if (e.type === "dragleave") {
      setDragActive(false);
    }
  };

  const handleDrop = (e: React.DragEvent) => {
    e.preventDefault();
    e.stopPropagation();
    setDragActive(false);

    if (disabled) return;

    const files = e.dataTransfer.files;
    if (files && files[0]) {
      handleFile(files[0]);
    }
  };

  const handleFileInput = (e: React.ChangeEvent<HTMLInputElement>) => {
    if (disabled) return;
    
    const files = e.target.files;
    if (files && files[0]) {
      handleFile(files[0]);
    }
  };

  const openFileDialog = () => {
    if (!disabled && fileInputRef.current) {
      fileInputRef.current.click();
    }
  };

  const clearFile = () => {
    setSelectedFile(null);
    if (fileInputRef.current) {
      fileInputRef.current.value = '';
    }
  };

  const formatFileSize = (bytes: number): string => {
    if (bytes === 0) return '0 Bytes';
    const k = 1024;
    const sizes = ['Bytes', 'KB', 'MB', 'GB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
  };

  const getAudioDuration = (file: File): Promise<number> => {
    return new Promise((resolve) => {
      const audio = new Audio();
      const url = URL.createObjectURL(file);
      
      audio.addEventListener('loadedmetadata', () => {
        URL.revokeObjectURL(url);
        resolve(audio.duration);
      });
      
      audio.addEventListener('error', () => {
        URL.revokeObjectURL(url);
        resolve(0);
      });
      
      audio.src = url;
    });
  };

  return (
    <Card className="p-4">
      <div className="space-y-4">
        {/* File Upload Area */}
        <div
          className={`
            border-2 border-dashed rounded-lg p-6 text-center transition-all duration-200
            ${dragActive 
              ? 'border-primary bg-primary/5' 
              : 'border-muted-foreground/25 hover:border-muted-foreground/50'
            }
            ${disabled ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}
          `}
          onDragEnter={handleDrag}
          onDragLeave={handleDrag}
          onDragOver={handleDrag}
          onDrop={handleDrop}
          onClick={openFileDialog}
        >
          <input
            ref={fileInputRef}
            type="file"
            accept={acceptedFormats.join(',')}
            onChange={handleFileInput}
            className="hidden"
            disabled={disabled}
          />

          <div className="space-y-3">
            <div className="mx-auto w-12 h-12 bg-muted rounded-full flex items-center justify-center">
              <Upload className="w-6 h-6 text-muted-foreground" />
            </div>
            
            <div>
              <p className="text-sm font-medium">
                Drop audio file here or click to browse
              </p>
              <p className="text-xs text-muted-foreground mt-1">
                Supports WAV, M4A, MP3, WebM, OGG (max 50MB)
              </p>
            </div>
          </div>
        </div>

        {/* Selected File Display */}
        {selectedFile && (
          <div className="bg-muted/50 rounded-lg p-3 space-y-2">
            <div className="flex items-center justify-between">
              <div className="flex items-center space-x-2">
                <FileAudio className="w-4 h-4 text-muted-foreground" />
                <span className="text-sm font-medium truncate max-w-[200px]">
                  {selectedFile.name}
                </span>
              </div>
              <Button
                variant="ghost"
                size="sm"
                onClick={clearFile}
                className="h-6 w-6 p-0"
                disabled={disabled}
              >
                <X className="w-3 h-3" />
              </Button>
            </div>
            
            <div className="text-xs text-muted-foreground space-y-1">
              <div>Size: {formatFileSize(selectedFile.size)}</div>
              <div>Type: {selectedFile.type || 'Unknown'}</div>
              <div className="flex items-center space-x-1">
                <AlertCircle className="w-3 h-3" />
                <span>Ready for transcription</span>
              </div>
            </div>
          </div>
        )}

        {/* Supported Formats Info */}
        <div className="text-xs text-muted-foreground">
          <p className="font-medium mb-1">Supported formats:</p>
          <ul className="list-disc list-inside space-y-0.5">
            <li>WAV - Uncompressed audio (best quality)</li>
            <li>M4A - Apple audio format</li>
            <li>MP3 - Compressed audio</li>
            <li>WebM - Web audio format</li>
            <li>OGG - Open source audio format</li>
          </ul>
        </div>
      </div>
    </Card>
  );
}